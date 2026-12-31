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
      .sheet(
        isPresented: Binding(
          get: { session.navigation.showingAccount },
          set: { session.navigation.showingAccount = $0 })
      ) {
        PhoneAccountSheet(session: session)
      }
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
      let unread = session.model.connected ? session.model.totalUnreadRoomMessages() : 0
      if #available(iOS 18, *) {
        TabView(selection: $navigation.tab) {
          ForEach(MobileTab.allCases) { tab in
            Tab(tab.rawValue, systemImage: tab.symbol, value: tab) {
              stack(tab)
            }
            .badge(tab == .messages ? unread : 0)
          }
        }.tabViewStyle(.sidebarAdaptable)
      } else {
        if legacySizeClass == .regular {
          NavigationSplitView {
            List(MobileTab.allCases) { tab in
              Button {
                navigation.tab = tab
              } label: {
                HStack {
                  Label(tab.rawValue, systemImage: tab.symbol)
                  if tab == .messages && unread > 0 {
                    Spacer()
                    Text("\(unread)")
                      .font(.caption2.weight(.semibold))
                      .padding(.horizontal, 6).padding(.vertical, 2)
                      .foregroundStyle(.white)
                      .background(Color.accentColor, in: Capsule())
                  }
                }
              }
            }.navigationTitle("Foundation")
          } detail: {
            stack(navigation.tab)
          }
        } else {
          TabView(selection: $navigation.tab) {
            ForEach(MobileTab.allCases) { tab in
              stack(tab)
                .tabItem { Label(tab.rawValue, systemImage: tab.symbol) }
                .badge(tab == .messages ? unread : 0)
                .tag(tab)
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
            case .aiAssistant:
              PhoneChat(session: session)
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
            case .versionHistory: PhoneVersionHistory(session: session)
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
      case .tasks: PhoneTasks(session: session)
      case .messages: PhoneMessages(session: session)
      case .agents: PhoneAgents(session: session)
      case .library: PhoneLibrary(session: session)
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

  struct PhoneAccountToolbarButton: View {
    let session: MobileSession

    private var initials: String {
      let name = session.model.actor?.name ?? "F"
      let parts = name.split(separator: " ")
      if parts.count >= 2, let first = parts.first?.first, let last = parts.last?.first {
        return "\(first)\(last)".uppercased()
      }
      return String(name.prefix(2)).uppercased()
    }

    var body: some View {
      Button {
        session.navigation.showingAccount = true
      } label: {
        ZStack(alignment: .topTrailing) {
          Circle()
            .fill(Color.accentColor.opacity(0.16))
            .frame(width: 30, height: 30)
            .overlay {
              Text(initials)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            }
          if !session.model.unresolved.isEmpty || !session.model.connected {
            Circle()
              .fill(Color.orange)
              .frame(width: 8, height: 8)
          }
        }
      }
      .accessibilityLabel("Account and settings")
      .accessibilityIdentifier("phone-account-button")
    }
  }

  struct PhoneStatusCallout: View {
    let session: MobileSession

    var body: some View {
      let model = session.model
      if !model.unresolved.isEmpty {
        Button {
          session.navigation.showingAccount = true
        } label: {
          HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text("\(model.unresolved.count) unconfirmed action(s). Review original submission.")
              .font(.footnote).foregroundStyle(.primary)
            Spacer()
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
          }
          .padding(.horizontal, 16).padding(.vertical, 10)
          .background(.orange.opacity(0.12))
        }
        .buttonStyle(.plain)
      } else if !model.connected {
        Button {
          session.navigation.showingAccount = true
        } label: {
          HStack(spacing: 8) {
            Image(systemName: "wifi.slash").foregroundStyle(.orange)
            Text("Offline · Saved reports only")
              .font(.footnote).foregroundStyle(.primary)
            Spacer()
            Text(session.busy ? "Connecting…" : "Connect")
              .font(.footnote.weight(.semibold)).foregroundStyle(Color.accentColor)
          }
          .padding(.horizontal, 16).padding(.vertical, 10)
          .background(.orange.opacity(0.12))
        }
        .buttonStyle(.plain)
      }
    }
  }
#endif
