#if os(iOS)
  import FoundationCore
  import SwiftUI

  struct PhoneInbox: View {
    let session: MobileSession
    @State private var retainedID = ""
    @State private var openedID: String?
    private var model: AppModel { session.model }
    private var query: ReadQuery {
      model.inboxFolder == "pending"
        ? ReadQuery(.inbox, urgent: model.inboxUrgent)
        : ReadQuery(.messageHistory, folder: model.inboxFolder)
    }
    var body: some View {
      @Bindable var model = session.model
      List {
        Section {
          Picker("Mailbox", selection: $model.inboxFolder) {
            Text("Pending").tag("pending")
            Text("Received").tag("received")
            Text("Sent").tag("sent")
          }.pickerStyle(.segmented)
          if model.inboxFolder == "pending" { Toggle("Urgent only", isOn: $model.inboxUrgent) }
          Text(
            "One row per thread, anchored by the first message. Opening never acknowledges reading."
          )
          .font(.footnote).foregroundStyle(.secondary)
          HStack {
            TextField("Open retained message by ID", text: $retainedID).textInputAutocapitalization(
              .never
            ).autocorrectionDisabled()
            Button("Open") { openedID = retainedID.trimmingCharacters(in: .whitespacesAndNewlines) }
              .disabled(retainedID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          }
        }
        Section(
          "\(model.conversations(query).count) conversations / \(model.resource(query).items.count) matching messages loaded"
        ) {
          PhoneResource(state: model.resource(query)) { _ in
            ForEach(model.conversations(query)) { conversation in
              NavigationLink {
                PhoneConversation(session: session, id: conversation.id, listQuery: query)
              } label: {
                VStack(alignment: .leading, spacing: 10) {
                  HStack {
                    Text(
                      model.name(
                        for: MessageConversation.otherParty(
                          conversation.original ?? conversation.latest, actorID: model.actor?.id))
                    ).font(.headline)
                    if conversation.urgent {
                      Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                        .accessibilityLabel("Urgent")
                    }
                  }
                  if let original = conversation.original {
                    Text(original["body"]?.string ?? "Not supplied").lineLimit(3)
                    PhoneTimestamp(seconds: original["created_at"]?.integer, label: "Started")
                  } else {
                    Text("Loading original message...").foregroundStyle(.secondary)
                  }
                  PhoneTimestamp(
                    seconds: conversation.latest?["created_at"]?.integer, label: "Latest loaded")
                  Text("\(conversation.messages.count) matching messages loaded").font(.caption)
                    .foregroundStyle(.secondary)
                }.padding(.vertical, 8)
              }
            }
            PhonePager(model: model, query: query)
          }
        }
      }.navigationTitle("Inbox")
        .toolbar {
          PhoneAction(
            title: "New", symbol: "square.and.pencil", session: session, request: .init(.message))
        }
        .navigationDestination(
          isPresented: Binding(
            get: { openedID != nil }, set: { if !$0 { openedID = nil } })
        ) {
          if let openedID { PhoneConversation(session: session, id: openedID, listQuery: query) }
        }
        .task(id: query) {
          model.section = .inbox
          model.activeQueries = [query]
          await model.load(query)
        }
        .task(id: model.resource(query).capturedAt) { await model.loadConversationOrigins(query) }
    }
  }

  private struct PhoneConversation: View {
    let session: MobileSession
    let id: String
    let listQuery: ReadQuery
    private var model: AppModel { session.model }
    private var selectedQuery: ReadQuery { ReadQuery(.message, id: id) }
    private var selected: JSONValue? {
      model.resource(selectedQuery).value ?? model.resource(listQuery).items.first { $0.id == id }
    }
    private var rootID: String { selected.flatMap(MessageConversation.rootID) ?? id }
    private var originalQuery: ReadQuery { ReadQuery(.message, id: rootID) }
    private var threadQuery: ReadQuery { ReadQuery(.threadPage, id: rootID) }
    private var replies: [JSONValue] {
      chronological((selected.map { [$0] } ?? []) + model.resource(threadQuery).items)
        .filter { $0.id != rootID }
    }
    var body: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          PhoneResource(state: model.resource(originalQuery)) { original in
            PhoneCard {
              Text("Original message").font(.title2.bold())
              PhoneMessage(session: session, message: original)
            }
          }
          Text("Replies").font(.title2.bold())
          PhoneResource(state: model.resource(threadQuery)) { _ in
            ForEach(replies, id: \.id) { message in
              PhoneCard { PhoneMessage(session: session, message: message) }
            }
            PhonePager(model: model, query: threadQuery)
          }
          Text(
            "Read receipts and dispositions apply to each message, not the conversation. Counts cover loaded records only."
          )
          .font(.footnote).foregroundStyle(.secondary)
        }.padding(20).frame(maxWidth: 850).frame(maxWidth: .infinity)
      }.background(Color(.systemGroupedBackground)).navigationTitle(
        model.name(
          for: MessageConversation.otherParty(
            model.resource(originalQuery).value ?? selected, actorID: model.actor?.id))
      )
      .navigationBarTitleDisplayMode(.inline)
      .task(id: id) { await model.load(selectedQuery) }
      .task(id: rootID) {
        model.section = .inbox
        model.activeQueries = [listQuery, selectedQuery, originalQuery, threadQuery]
        await model.load(originalQuery)
        await model.load(threadQuery)
      }
    }
  }

  private struct PhoneMessage: View {
    let session: MobileSession
    let message: JSONValue
    @State private var diagnosis = false
    private var model: AppModel { session.model }
    var body: some View {
      VStack(alignment: .leading, spacing: 14) {
        Text(model.name(for: message["sender_id"]?.string)).font(.headline)
        PhoneTimestamp(seconds: message["created_at"]?.integer, label: "Sent")
        Text(message["body"]?.string ?? "Not supplied").textSelection(.enabled)
        Text("Disposition: \(message["state"]?.string ?? "Not supplied")").font(.subheadline)
        if let read = message["read_at"]?.integer, read > 0 {
          PhoneTimestamp(seconds: read, label: "Read")
        } else {
          Text("Read not acknowledged").font(.caption).foregroundStyle(.secondary)
        }
        if let expiry = message["expires_at"]?.integer, expiry > 0 {
          PhoneTimestamp(seconds: expiry, label: "Expires")
        }
        if let id = message.id {
          if ["direct", "request", "request-update"].contains(message["kind"]?.string ?? "") {
            PhoneAction(
              title: "Reply", symbol: "arrowshape.turn.up.left", session: session,
              request: .init(.reply, target: id, basis: message))
          }
          if message["recipient_id"]?.string == model.actor?.id,
            message["kind"]?.string != "agent-operation"
          {
            PhoneAction(
              title: "Mark read", symbol: "eye", session: session,
              request: .init(.messageRead, target: id, basis: message))
            PhoneAction(
              title: "Handled / defer", symbol: "checkmark.circle", session: session,
              request: .init(.messageReceipt, target: id, basis: message))
            if message["request"] != nil {
              PhoneAction(
                title: "Report actual request state", symbol: "text.badge.checkmark",
                session: session, request: .init(.requestReport, target: id, basis: message))
            }
          }
          Toggle("Inspect reply diagnosis", isOn: $diagnosis)
            .onChange(of: diagnosis) { _, value in
              if value { Task { await model.load(ReadQuery(.messageDiagnostics, id: id)) } }
            }
          if diagnosis {
            PhoneResource(state: model.resource(ReadQuery(.messageDiagnostics, id: id))) {
              PhoneRecord(value: $0)
            }
          }
        }
        Text(
          message["response_requested"]?.boolean == true
            ? "An AI response was requested; this does not prove execution."
            : "No automatic AI response requested."
        )
        .font(.footnote).foregroundStyle(.secondary)
        PhoneRecord(value: message, title: "Message, reply and request metadata")
      }
    }
  }
#endif
