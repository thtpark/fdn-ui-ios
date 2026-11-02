#if os(iOS)
  import FoundationCore
  import SwiftUI
  import UIKit

  public struct FoundationMobileView: View {
    @Bindable private var session: MobileSession
    @Environment(\.scenePhase) private var phase
    @Environment(\.horizontalSizeClass) private var legacySizeClass

    public init(session: MobileSession) { self.session = session }

    public var body: some View {
      @Bindable var model = session.model
      VStack(spacing: 0) {
        if session.preview {
          Text("PREVIEW - Fictional data. Nothing is published or executed.")
            .font(.caption.weight(.semibold)).padding(10).frame(maxWidth: .infinity)
            .background(.yellow.opacity(0.15)).accessibilityIdentifier("preview-banner")
        }
        tabs
      }
      .tint(Color(red: 0.18, green: 0.43, blue: 0.40))
      .sheet(item: $model.editor) { PhoneEditor(session: session, request: $0) }
      .sheet(item: $model.humanHelp) { PhoneHumanHelpSheet(session: session, help: $0) }
      .sheet(item: $model.announcement) { PhoneAnnouncement(session: session, request: $0) }
      .modifier(PhoneNotice(notice: $model.notice))
      .task(
        id: ScreenActivity(
          screen: session.navigation.screen(model: model), connected: model.connected,
          foreground: session.foreground)
      ) { await session.show(session.navigation.screen(model: model)) }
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
            case .conversation(let id, let list):
              PhoneConversation(session: session, id: id, listQuery: list)
            case .records(let query, let title):
              PhoneRecords(session: session, query: query, title: title)
            case .agent(let id): PhoneAgent(session: session, id: id)
            case .project(let id): PhoneProject(session: session, id: id)
            case .connection: PhoneConnection(session: session)
            case .proposals: PhoneProposals(session: session)
            case .help: PhoneHelp(session: session)
            case .guide(let path): PhoneGuide(session: session, path: path)
            case .capabilities: PhoneCapabilities(session: session)
            case .files: PhoneSharedLibrary(session: session, files: true)
            case .publications: PhoneSharedLibrary(session: session, files: false)
            }
          }
      }
    }

    @ViewBuilder private func destination(_ tab: MobileTab) -> some View {
      switch tab {
      case .home: PhoneHome(session: session)
      case .tasks: PhoneTasks(session: session)
      case .inbox: PhoneInbox(session: session)
      case .notes: PhoneNotes(session: session)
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
            NavigationLink("Connection and this device", value: MobileDestination.connection)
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
              Text("Loaded scope, not global totals. Displayed incoming messages are marked read.")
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
                  NavigationLink(
                    value: MobileDestination.task(
                      id, list: ReadQuery(.tasks, assignee: model.actor?.id ?? ""))
                  ) {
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
                NavigationLink("Review original actions", value: MobileDestination.proposals)
              }
            }
          }
        }.padding(20).frame(maxWidth: 850).frame(maxWidth: .infinity)
      }.background(Color(.systemGroupedBackground)).navigationTitle("Foundation")
        .navigationBarTitleDisplayMode(.inline)
    }
  }
#endif
