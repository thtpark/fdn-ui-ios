#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI

  struct PhoneInbox: View {
    let session: MobileSession
    private var model: AppModel { session.model }
    private var query: ReadQuery {
      session.navigation.inboxQuery(model: model)
    }
    var body: some View {
      @Bindable var model = session.model
      @Bindable var navigation = session.navigation
      List {
        Section {
          Picker("Mailbox", selection: $model.inboxFolder) {
            Text("Pending").tag("pending")
            Text("Received").tag("received")
            Text("Sent").tag("sent")
          }.pickerStyle(.segmented)
          if model.inboxFolder == "pending" { Toggle("Urgent only", isOn: $model.inboxUrgent) }
          DisclosureGroup("Open message by ID") {
            HStack {
              TextField("Message ID", text: $navigation.retainedMessageID)
                .textInputAutocapitalization(
                  .never
                ).autocorrectionDisabled().accessibilityLabel("Message ID")
              Button("Open") {
                navigation.paths[navigation.tab, default: []].append(
                  .conversation(
                    navigation.retainedMessageID.trimmingCharacters(in: .whitespacesAndNewlines),
                    list: query))
              }
              .disabled(
                navigation.retainedMessageID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
              )
            }
          }
        }
        Section(
          model.resource(query).value == nil
            ? "Conversations"
            : "\(model.conversations(query).count) conversations / \(model.resource(query).items.count) matching messages loaded"
        ) {
          PhoneResource(state: model.resource(query)) { _ in
            if model.resource(query).items.isEmpty {
              Text("No messages in this page.").foregroundStyle(.secondary)
            }
            ForEach(model.conversations(query)) { conversation in
              NavigationLink(value: MobileDestination.conversation(conversation.id, list: query)) {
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
                    MarkdownPreview(original["body"]?.string ?? "Not supplied").lineLimit(3)
                    PhoneTimestamp(seconds: original["created_at"]?.integer, label: "Started")
                  } else {
                    Text(
                      model.resource(ReadQuery(.message, id: conversation.id)).failure == nil
                        ? "Loading original message..." : "Original message unavailable"
                    ).foregroundStyle(.secondary)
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
          if #available(iOS 27, *) {
            ToolbarItem(placement: .topBarPinnedTrailing) { compose }
          } else {
            ToolbarItem(placement: .primaryAction) { compose }
          }
        }
        .task(id: model.resource(query).capturedAt) { await model.loadConversationOrigins(query) }
    }

    private var compose: some View {
      PhoneAction(
        title: "New message", symbol: "square.and.pencil", session: session,
        request: .init(.message))
    }
  }

  struct PhoneConversation: View {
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
        LazyVStack(alignment: .leading, spacing: 20) {
          if model.resource(originalQuery).value != nil || model.resource(threadQuery).value != nil
          {
            Text("Displayed incoming messages are marked read.").font(.footnote)
              .foregroundStyle(.secondary)
          }
          PhoneResource(state: model.resource(originalQuery)) { original in
            PhoneCard {
              Text("Original message").font(.title2.bold())
              PhoneMessage(session: session, message: original)
            }
          }
          if model.resource(threadQuery).value != nil || model.resource(threadQuery).failure == nil
            || model.resource(threadQuery).failure != model.resource(originalQuery).failure
          {
            Text("Replies").font(.title2.bold())
            PhoneResource(state: model.resource(threadQuery)) { _ in
              if replies.isEmpty { Text("No replies loaded.").foregroundStyle(.secondary) }
              ForEach(replies, id: \.id) { message in
                PhoneCard { PhoneMessage(session: session, message: message) }
              }
              PhonePager(model: model, query: threadQuery)
            }
          }
        }.padding(20).frame(maxWidth: 850).frame(maxWidth: .infinity)
      }.background(Color(.systemGroupedBackground)).navigationTitle(
        MessageConversation.otherParty(
          model.resource(originalQuery).value ?? selected, actorID: model.actor?.id
        ).map { model.name(for: $0) } ?? "Conversation"
      )
      .navigationBarTitleDisplayMode(.inline)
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
        MessageContent(model: model, message: message)
        HumanHelpButton(model: model, message: message)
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
          if MessageConversation.otherParty(message, actorID: model.actor?.id) != nil,
            ["direct", "request", "request-update"].contains(message["kind"]?.string ?? "")
          {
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
              title: "Handle / defer", symbol: "checkmark.circle", session: session,
              request: .init(.messageReceipt, target: id, basis: message))
            if message["request"] != nil {
              PhoneAction(
                title: "Report actual request state", symbol: "text.badge.checkmark",
                session: session, request: .init(.requestReport, target: id, basis: message))
            }
          }
          Toggle("Response details", isOn: $diagnosis)
            .onChange(of: diagnosis) { _, value in
              if value { Task { await model.load(ReadQuery(.messageDiagnostics, id: id)) } }
            }
          if diagnosis {
            PhoneResource(state: model.resource(ReadQuery(.messageDiagnostics, id: id))) {
              PhoneRecord(value: $0)
            }
          }
        }
        LabeledContent(
          "Response",
          value: message["response_requested"]?.boolean.map { $0 ? "Requested" : "Not requested" }
            ?? "Not supplied"
        ).font(.footnote).foregroundStyle(.secondary)
        PhoneRecord(value: message, title: "Message, reply and request metadata")
      }
    }
  }
#endif
