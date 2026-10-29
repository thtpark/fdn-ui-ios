#if os(iOS)
  import FoundationCore
  import SwiftUI
  import UIKit

  private enum PhoneTab: String, CaseIterable, Identifiable {
    case home = "Home"
    case tasks = "Tasks"
    case inbox = "Inbox"
    case notes = "Notes"
    case more = "More"
    var id: String { rawValue }
    var symbol: String {
      switch self {
      case .home: "square.grid.2x2"
      case .tasks: "checklist"
      case .inbox: "tray"
      case .notes: "note.text"
      case .more: "ellipsis.circle"
      }
    }
  }

  public struct FoundationMobileView: View {
    @Bindable private var session: MobileSession
    @Environment(\.scenePhase) private var phase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var tab = PhoneTab.home

    public init(session: MobileSession) { self.session = session }

    public var body: some View {
      @Bindable var model = session.model
      VStack(spacing: 0) {
        if session.preview {
          Text("PREVIEW - Fictional data. Nothing is published or executed.")
            .font(.caption.weight(.semibold)).padding(10).frame(maxWidth: .infinity)
            .background(.yellow.opacity(0.15)).accessibilityIdentifier("preview-banner")
        }
        if sizeClass == .regular {
          NavigationSplitView {
            List(PhoneTab.allCases) { item in
              Button {
                tab = item
              } label: {
                Label(item.rawValue, systemImage: item.symbol)
              }
            }.navigationTitle("Foundation")
          } detail: {
            NavigationStack { destination(tab) }
          }
        } else {
          TabView(selection: $tab) {
            ForEach(PhoneTab.allCases) { item in
              NavigationStack { destination(item) }
                .tabItem { Label(item.rawValue, systemImage: item.symbol) }.tag(item)
            }
          }
        }
      }
      .tint(Color(red: 0.18, green: 0.43, blue: 0.40))
      .sheet(item: $model.editor) { PhoneEditor(session: session, request: $0) }
      .alert(
        "Foundation",
        isPresented: Binding(
          get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })
      ) {
        Button("OK") { model.notice = nil }
      } message: {
        Text(model.notice ?? "")
      }
      .task { if phase == .active { await session.activate() } }
      .onChange(of: phase) { _, value in
        Task {
          if value == .active { await session.activate() } else { await session.suspend() }
        }
      }
      .onReceive(
        NotificationCenter.default.publisher(
          for: UIApplication.protectedDataWillBecomeUnavailableNotification)
      ) { _ in
        Task { await session.suspend() }
      }
    }

    @ViewBuilder private func destination(_ tab: PhoneTab) -> some View {
      switch tab {
      case .home: PhoneHome(session: session)
      case .tasks: PhoneTasks(session: session)
      case .inbox: PhoneInbox(session: session)
      case .notes: PhoneNotes(session: session)
      case .more: PhoneMore(session: session)
      }
    }
  }

  private struct PhoneHome: View {
    let session: MobileSession
    private var model: AppModel { session.model }
    var body: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          HStack(spacing: 14) {
            PhoneDiamond()
            VStack(alignment: .leading, spacing: 5) {
              Text(model.actor?.name ?? "Your Foundation").font(.largeTitle.bold())
              Text(session.preview ? "Fictional Founder device" : "Foreground Founder device")
                .foregroundStyle(.secondary)
            }
          }
          PhoneCard {
            Label(
              model.connected ? "Foreground runtime connected" : "Not connected",
              systemImage: model.connected ? "link" : "link.badge.plus"
            )
            .font(.headline)
            Text("This phone does not run providers, claim work or publish desktop worker health.")
              .foregroundStyle(.secondary)
            if let actor = model.actor {
              Text(actor.mode == "manual" ? "Manual mode" : "AI mode - viewing only").font(
                .title3.bold())
              Text("Mode is shared across this Founder's devices.").font(.footnote).foregroundStyle(
                .secondary)
            }
            NavigationLink("Connection and this device") { PhoneConnection(session: session) }
            if !model.connected {
              Button(session.busy ? "Connecting..." : "Connect") {
                Task { await session.connect() }
              }
              .buttonStyle(.borderedProminent).disabled(session.busy)
            }
          }
          if let error = model.connectionError { PhoneError(text: error) }
          if let error = session.setupError { PhoneError(text: error) }
          if let error = model.watchError { PhoneError(text: error) }
          if model.connected {
            PhoneCard {
              Text("Needs your attention").font(.title2.bold())
              LabeledContent(
                "Pending messages loaded", value: "\(model.resource(ReadQuery(.inbox)).items.count)"
              )
              LabeledContent(
                "Assigned tasks loaded",
                value:
                  "\(model.resource(ReadQuery(.tasks, assignee: model.actor?.id ?? "")).items.count)"
              )
              LabeledContent(
                "Mentions loaded", value: "\(model.resource(ReadQuery(.mentions)).items.count)")
              Text("Loaded scope, not global totals. Opening a message does not mark it read.")
                .font(.footnote).foregroundStyle(.secondary)
            }
            PhoneCard {
              Text("Write something").font(.title2.bold())
              PhoneAction(
                title: "Message", symbol: "square.and.pencil", session: session,
                request: .init(.message))
              PhoneAction(
                title: "Create task", symbol: "plus", session: session, request: .init(.taskCreate))
            }
            PhoneCard {
              Text("Recent shared work").font(.title2.bold())
              Text("These records describe the shared agent, not execution on this phone.")
                .font(.footnote).foregroundStyle(.secondary)
              ForEach(
                model.resource(ReadQuery(.tasks, assignee: model.actor?.id ?? "")).items.prefix(3),
                id: \.id
              ) { task in
                if let id = task.id {
                  NavigationLink {
                    PhoneTaskDetail(
                      session: session, id: id,
                      listQuery: ReadQuery(.tasks, assignee: model.actor?.id ?? ""))
                  } label: {
                    VStack(alignment: .leading, spacing: 6) {
                      Text(task["title"]?.string ?? "Task").font(.headline)
                      Text(task["status"]?.string ?? "Unknown state").foregroundStyle(.secondary)
                    }.frame(minHeight: 44)
                  }
                }
              }
            }
            if !model.unresolved.isEmpty {
              PhoneCard {
                Text("Unresolved actions").font(.headline)
                Text("Retained proposals must be reconciled exactly, not sent as replacements.")
                NavigationLink("Review original actions") { PhoneProposals(session: session) }
              }
            }
          }
        }.padding(20).frame(maxWidth: 850).frame(maxWidth: .infinity)
      }.background(Color(.systemGroupedBackground)).navigationTitle("Foundation")
        .navigationBarTitleDisplayMode(.inline)
        .task {
          model.section = .overview
          if model.connected { await model.refreshOverview() }
        }
    }
  }
#endif
