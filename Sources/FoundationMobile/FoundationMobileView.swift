#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI
  import UIKit

  public struct FoundationMobileView: View {
    @Bindable private var session: MobileSession
    @Environment(\.scenePhase) private var phase
    @Environment(\.horizontalSizeClass) private var legacySizeClass
    @Environment(\.colorScheme) private var colorScheme

    public init(session: MobileSession) { self.session = session }

    public var body: some View {
      @Bindable var model = session.model
      VStack(spacing: 0) {
        if session.preview {
          Text("Preview - Fictional data. Changes are not published.")
            .font(.caption.weight(.semibold)).padding(10).frame(maxWidth: .infinity)
            .background(.yellow.opacity(0.15)).accessibilityIdentifier("preview-banner")
        }
        if let warning = session.warningNotice {
          HStack(alignment: .top, spacing: 8) {
            Label(warning, systemImage: "exclamationmark.triangle")
              .font(.callout).textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
              .accessibilityIdentifier("operation-warning")
            Button("Dismiss warning", systemImage: "xmark") { session.dismissWarning() }
              .labelStyle(.iconOnly).buttonStyle(.plain).frame(minWidth: 44, minHeight: 44)
              .accessibilityIdentifier("dismiss-operation-warning")
          }
          .padding(.horizontal, 16).foregroundStyle(.orange)
          .background(.orange.opacity(0.1))
        }
        tabs
      }
      .tint(
        colorScheme == .dark
          ? Color(red: 0.65, green: 0.58, blue: 0.89)
          : Color(red: 0.34, green: 0.27, blue: 0.58)
      )
      .labeledContentStyle(PhoneValueStyle())
      .onOpenURL { url in
        guard let reference = EntityReference(url: url) else {
          model.notice = "This Foundation link is not a supported entity reference."
          return
        }
        session.navigation.openReference(reference)
      }
      .sheet(item: $model.editor) { PhoneEditor(session: session, request: $0) }
      .sheet(item: $model.humanHelp) { PhoneHumanHelpSheet(session: session, help: $0) }
      .sheet(item: $model.sharingHelp) { request in
        PhoneSharingViewer(session: session, target: request.target, mode: request.mode)
      }
      .sheet(item: $model.announcement) { PhoneAnnouncement(session: session, request: $0) }
      .modifier(PhoneNotice(notice: $session.errorNotice))
      .task(
        id: ScreenActivity(
          screen: session.navigation.screen(model: model), connected: model.connected,
          foreground: session.foreground)
      ) { await session.show(session.navigation.screen(model: model)) }
      .task { if phase == .active { await session.activate() } }
      .onChange(of: phase) { _, value in
        Task {
          switch value {
          case .active:
            await session.activate()
          case .inactive:
            session.enterInactive()
          case .background:
            await session.enterBackground()
          @unknown default:
            break
          }
        }
      }
      .onReceive(
        NotificationCenter.default.publisher(
          for: UIApplication.protectedDataWillBecomeUnavailableNotification)
      ) { _ in
        session.enterInactive()
      }
      .entityLinks(model: model) { session.navigation.openReference($0) }
    }

    @ViewBuilder private var tabs: some View {
      @Bindable var navigation = session.navigation
      if #available(iOS 18, *) {
        TabView(selection: $navigation.tab) {
          ForEach(MobileTab.allCases) { tab in
            Tab(tab.rawValue, systemImage: tab.symbol, value: tab) { stack(tab) }
          }
        }.tabViewStyle(.sidebarAdaptable)
      } else {
        if legacySizeClass == .regular {
          NavigationSplitView {
            List(MobileTab.allCases) { tab in
              Button {
                navigation.tab = tab
              } label: {
                Label(tab.rawValue, systemImage: tab.symbol)
              }
            }.navigationTitle("Foundation")
          } detail: {
            stack(navigation.tab)
          }
        } else {
          TabView(selection: $navigation.tab) {
            ForEach(MobileTab.allCases) { tab in
              stack(tab).tabItem { Label(tab.rawValue, systemImage: tab.symbol) }.tag(tab)
            }
          }
        }
      }
    }

    private func stack(_ tab: MobileTab) -> some View {
      @Bindable var navigation = session.navigation
      return NavigationStack(path: $navigation[path: tab]) {
        destination(tab)
          .navigationDestination(for: MobileDestination.self) { destination in
            switch destination {
            case .task(let id, let list): PhoneTaskDetail(session: session, id: id, listQuery: list)
            case .room(let id):
              PhoneRoomView(session: session, roomID: id)
            case .records(let query, let title):
              PhoneRecords(session: session, query: query, title: title)
            case .agent(let id): PhoneAgent(session: session, id: id)
            case .usage: PhoneCreditUsage(session: session)
            case .diagnostics:
              ScrollView {
                AgentDiagnosticsBrowser(model: session.model, controlsEnabled: session.foreground)
              }
              .navigationTitle("Agent diagnostics").navigationBarTitleDisplayMode(.inline)
            case .agentDiagnostics(let id):
              ScrollView {
                AgentDiagnosticsPanel(
                  model: session.model, agentID: id, controlsEnabled: session.foreground
                )
                .padding(20)
              }.navigationTitle("Agent diagnostics").navigationBarTitleDisplayMode(.inline)
            case .project(let id): PhoneProject(session: session, id: id)
            case .notes: PhoneNotes(session: session)
            case .reference(let reference):
              EntityRecordContent(model: session.model, reference: reference)
                .navigationTitle(reference.kind.title).navigationBarTitleDisplayMode(.inline)
            case .connection: PhoneConnection(session: session)
            case .proposals: PhoneProposals(session: session)
            case .help: PhoneHelp(session: session)
            case .guide(let path): PhoneGuide(session: session, path: path)
            case .capabilities: PhoneCapabilities(session: session)
            case .files: PhoneFilesView(session: session)
            case .publications: PhoneSharedLibrary(session: session, files: false)
            }
          }
      }
    }

    @ViewBuilder private func destination(_ tab: MobileTab) -> some View {
      switch tab {
      case .home: PhoneHome(session: session)
      case .chat: PhoneChat(session: session)
      case .tasks: PhoneTasks(session: session)
      case .messages: PhoneMessages(session: session)
      case .more: PhoneMore(session: session)
      }
    }
  }

  private struct ScreenActivity: Equatable {
    let screen: MobileScreen
    let connected: Bool
    let foreground: Bool
  }

  private struct PhoneNotice: ViewModifier {
    @Binding var notice: String?
    func body(content: Content) -> some View {
      if #available(iOS 27, *) {
        content.alert("Foundation", item: $notice) { _ in
          Button("OK") { notice = nil }
        } message: {
          Text($0)
        }
      } else {
        content.alert(
          "Foundation",
          isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } }),
          presenting: notice
        ) { _ in
          Button("OK") { notice = nil }
        } message: {
          Text($0)
        }
      }
    }
  }

  private struct PhoneHome: View {
    let session: MobileSession
    private var model: AppModel { session.model }
    var body: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          PhoneCard {
            if let actor = model.actor {
              HStack {
                Text(actor.name).font(.title2.bold())
                Spacer()
                Text(actor.founder ? "Founder" : "Agent").foregroundStyle(.secondary)
              }
              LabeledContent("Mode", value: actor.mode == "ai" ? "AI" : "Manual")
              LabeledContent(
                "Credit usage",
                value: CreditUsageFormatting.compactSummary(from: actor.raw) ?? "0 credits")
              if actor.founder {
                NavigationLink("Credit usage & resets", value: MobileDestination.usage)
                  .accessibilityIdentifier("home-open-usage")
              }
            }
            LabeledContent(
              "Foreground connection", value: model.connected ? "Connected" : "Not connected")
            NavigationLink("Connection and identity", value: MobileDestination.connection)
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
            PhoneActionRow {
              if model.actor?.founder == true {
                Button {
                  session.navigation.tab = .chat
                } label: {
                  Label("AI Chat", systemImage: "sparkles").frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("home-open-chat")
              }
              Button {
                session.navigation.tab = .messages
              } label: {
                Label("Messages", systemImage: "bubble.left.and.bubble.right")
                  .frame(minWidth: 44, minHeight: 44)
              }
              .buttonStyle(.borderedProminent)
              PhoneAction(
                title: "Create task", symbol: "plus", session: session, request: .init(.taskCreate))
            }
            PhoneCard {
              Text("Attention").font(.title2.bold())
              summary("Unread messages", query: ReadQuery(.rooms), tab: .messages)
              summary(
                "Assigned tasks",
                query: ReadQuery(.tasks, assignee: model.actor?.id ?? ""), tab: .tasks)
              summary("Pending mentions", query: ReadQuery(.mentions), tab: .more)
            }
            PhoneCard {
              Text("Assigned tasks").font(.title2.bold())
              let query = ReadQuery(.tasks, assignee: model.actor?.id ?? "")
              PhoneResource(state: model.resource(query)) { _ in
                if model.resource(query).items.isEmpty {
                  Text("No assigned tasks loaded.").foregroundStyle(.secondary)
                }
                ForEach(model.resource(query).items.prefix(3), id: \.id) { task in
                  if let id = task.id {
                    NavigationLink(value: MobileDestination.task(id, list: query)) {
                      VStack(alignment: .leading, spacing: 6) {
                        EntityText(task["title"]?.string ?? id).font(.headline)
                        Text(model.name(for: task["project_id"]?.string)).font(.subheadline)
                        Text(task["status"]?.string ?? "Unknown state").font(.caption)
                          .foregroundStyle(.secondary)
                      }.frame(minHeight: 44).contentShape(Rectangle())
                    }
                  }
                }
              }
            }
            if !model.unresolved.isEmpty {
              PhoneCard {
                Text("\(model.unresolved.count) unresolved actions").font(.headline)
                Text("Reconcile the original actions. Do not send replacements.")
                NavigationLink("Review original actions", value: MobileDestination.proposals)
              }
            }
          }
        }.padding(20).frame(maxWidth: 850).frame(maxWidth: .infinity)
      }.background(Color(.systemGroupedBackground)).navigationTitle("Home")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func summary(_ title: String, query: ReadQuery, tab: MobileTab) -> some View {
      Button {
        session.navigation.paths[tab] = []
        if query.kind == .tasks {
          session.navigation.taskMine = true
          session.navigation.taskSearch = ""
          session.navigation.taskStatus = ""
        } else if query.kind == .rooms {
          model.roomFilter = "all"
        }
        session.navigation.tab = tab
        if query.kind == .mentions {
          session.navigation.paths[tab, default: []].append(
            .records(query, title: "Your mentions"))
        }
      } label: {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(title)
          Spacer()
          VStack(alignment: .trailing, spacing: 4) {
            PhoneResource(state: model.resource(query)) { _ in
              if query.kind == .rooms {
                Text("\(model.totalUnreadRoomMessages()) unread").foregroundStyle(.secondary)
              } else {
                Text("\(model.resource(query).items.count) loaded").foregroundStyle(.secondary)
              }
            }
          }
          Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }.frame(minHeight: 44).contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityIdentifier("summary-\(query.kind.rawValue)")
    }
  }
#endif
