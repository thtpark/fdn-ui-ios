#if os(iOS)
  import Foundation
  import FoundationCore
  import FoundationMedia
  import Observation
  @preconcurrency import SwiftTerm
  import SwiftUI
  import UIKit
  import WebKit

  @MainActor
  private final class HumanTerminal: TerminalView {}

  @MainActor @Observable
  private final class PhoneBrowserBridge: NSObject {
    @ObservationIgnored weak var webView: WKWebView?
    var remoteSize: CGSize?
    var inputAllowed = false
    var inputRequested = false
    var canRequestInput = false

    func reset() {
      webView = nil
      remoteSize = nil
      inputAllowed = false
      inputRequested = false
      canRequestInput = false
    }

    func handleMessage(_ body: Any) {
      guard let dict = body as? [String: Any], let type = dict["type"] as? String else { return }
      switch type {
      case "framebufferSize":
        if let w = (dict["width"] as? NSNumber)?.doubleValue,
          let h = (dict["height"] as? NSNumber)?.doubleValue,
          w > 0, h > 0
        {
          remoteSize = CGSize(width: w, height: h)
        }
      case "inputState":
        if let allowed = dict["allowed"] as? Bool { inputAllowed = allowed }
        if let requested = dict["requested"] as? Bool { inputRequested = requested }
        if let canReq = dict["canRequest"] as? Bool { canRequestInput = canReq }
      case "remoteClipboard":
        if let text = dict["text"] as? String, !text.isEmpty {
          UIPasteboard.general.string = text
        }
      default:
        break
      }
    }

    func pasteFromSystemClipboard() {
      guard let webView, let text = UIPasteboard.general.string, !text.isEmpty,
        let encoded = try? JSONEncoder().encode(text),
        let jsonLiteral = String(data: encoded, encoding: .utf8)
      else { return }
      webView.evaluateJavaScript(
        "window.__fdnPasteClipboard && window.__fdnPasteClipboard(\(jsonLiteral))",
        completionHandler: nil)
    }

    func setInput(_ enable: Bool) {
      webView?.evaluateJavaScript(
        "window.__fdnSetInput && window.__fdnSetInput(\(enable ? "true" : "false"))",
        completionHandler: nil)
    }
  }

  private final class PhoneWeakViewerScriptHandler: NSObject, WKScriptMessageHandler {
    weak var bridge: PhoneBrowserBridge?
    init(bridge: PhoneBrowserBridge?) { self.bridge = bridge }
    func userContentController(
      _ userContentController: WKUserContentController, didReceive message: WKScriptMessage
    ) {
      MainActor.assumeIsolated {
        bridge?.handleMessage(message.body)
      }
    }
  }

  @MainActor @Observable
  private final class PhoneHumanConnection: NSObject, @preconcurrency TerminalViewDelegate {
    let terminal = HumanTerminal(frame: .zero)
    let browserBridge = PhoneBrowserBridge()
    private(set) var running = false
    private(set) var browser: URL?
    var humanLink: URL?
    var failure: String?
    @ObservationIgnored private var runtime: NativeRuntime?
    @ObservationIgnored private var human: UInt64?
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var writing: Task<Void, Never>?

    override init() {
      super.init()
      terminal.terminalDelegate = self
      terminal.autocorrectionType = .no
      terminal.spellCheckingType = .no
    }

    func run(
      runtime: NativeRuntime, help: HumanHelp, grant: JSONValue,
      operation: String
    ) async throws -> CLIResponse {
      self.runtime = runtime
      var fields: [String: JSONValue] = [
        "grant_id": .string(grant.id ?? ""), "help_message_id": .string(help.id),
        "provider": .string(help.provider),
      ]
      if help.mode == "vnc" {
        guard let assets = Bundle.main.url(forResource: "noVNC", withExtension: nil) else {
          throw CLIFailure.invalid("This build lacks its bundled trusted VNC viewer.")
        }
        fields["assets_dir"] = .string(assets.path)
      }
      return try await run(runtime: runtime, fields: fields, mode: help.mode, operation: operation)
    }

    func runSharing(runtime: NativeRuntime, target: String, mode: String, operation: String)
      async throws -> CLIResponse
    {
      var fields: [String: JSONValue] = ["target_id": .string(target), "mode": .string(mode)]
      if mode == "vnc" {
        guard let assets = Bundle.main.url(forResource: "noVNC", withExtension: nil) else {
          throw CLIFailure.invalid("This build lacks its bundled trusted VNC viewer.")
        }
        fields["assets_dir"] = .string(assets.path)
      }
      return try await run(runtime: runtime, fields: fields, mode: mode, operation: operation)
    }

    private func run(
      runtime: NativeRuntime, fields: [String: JSONValue], mode: String, operation: String
    ) async throws -> CLIResponse {
      self.runtime = runtime
      let opened = try await runtime.call(
        .object([
          "op": .string("human.open"), "operation_id": .string(operation),
          "body": .object(fields),
        ]))
      let id = try opened.data.requiredInteger("human_id")
      guard id > 0 else {
        throw CLIFailure.protocolError("Protected viewer omitted its owned handle.")
      }
      human = UInt64(id)
      running = true
      defer {
        running = false
        reading?.cancel()
        writing?.cancel()
        browser = nil
        humanLink = nil
        browserBridge.reset()
        terminal.feed(text: "\u{1b}c")
      }
      if mode == "vnc" {
        browser = try await runtime.humanURL(UInt64(id))
      } else {
        reading = Task { [weak self] in
          do {
            while let bytes = try await runtime.humanRead(UInt64(id)) {
              guard let self, !Task.isCancelled else { return }
              self.terminal.feed(byteArray: Array(bytes)[...])
            }
            try runtime.closeHuman(UInt64(id))
          } catch {
            guard let self, self.running, !Task.isCancelled else { return }
            self.failure = "Protected terminal disconnected; inspect the retained session."
            do { try runtime.closeHuman(UInt64(id)) } catch {
              self.failure =
                "Protected session cleanup is uncertain; preserve its original operation."
            }
          }
        }
      }
      let result = try await runtime.call(
        .object(["op": .string("human.wait"), "human_id": .integer(id)]))
      return CLIResponse(data: result.data, operationID: operation, warnings: [])
    }

    func disconnect() {
      guard let runtime, let human else { return }
      do { try runtime.closeHuman(human) } catch {
        failure = "Protected session cleanup requires inspection; no reconnect was attempted."
      }
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
      guard let runtime, let human, running else { return }
      let bytes = Data(data)
      let preceding = writing
      writing = Task { [weak self] in
        await preceding?.value
        do { try await runtime.humanWrite(human, data: bytes) } catch {
          self?.failure = "Protected terminal input was not delivered."
          if (error as? CLIFailure)?.code != "conflict" { self?.disconnect() }
        }
      }
    }
    func pasteFromSystemClipboard(mode: String) {
      if mode == "vnc" {
        browserBridge.pasteFromSystemClipboard()
      } else if running, let text = UIPasteboard.general.string, !text.isEmpty {
        send(source: terminal, data: Array(text.utf8)[...])
      }
    }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {}
    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) {}
    func clipboardCopy(source: TerminalView, content: Data) {
      guard let text = String(data: content, encoding: .utf8), !text.isEmpty else { return }
      UIPasteboard.general.string = text
    }
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
      guard let url = URL(string: link), url.scheme == "https",
        url.user == nil, url.password == nil
      else { return }
      humanLink = url
    }
  }

  private struct HumanTerminalSurface: UIViewRepresentable {
    let connection: PhoneHumanConnection
    func makeUIView(context: Context) -> TerminalView { connection.terminal }
    func updateUIView(_ uiView: TerminalView, context: Context) {}
    static func dismantleUIView(_ uiView: TerminalView, coordinator: ()) {
      uiView.feed(text: "\u{1b}c")
      uiView.resignFirstResponder()
    }
  }

  private struct PhoneHumanBrowser: UIViewRepresentable {
    let url: URL
    let loopback: Bool
    var bridge: PhoneBrowserBridge? = nil
    let failure: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> WKWebView {
      let configuration = WKWebViewConfiguration()
      configuration.websiteDataStore = .nonPersistent()
      configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
      configuration.ignoresViewportScaleLimits = !loopback
      if loopback {
        configuration.userContentController.add(
          PhoneWeakViewerScriptHandler(bridge: bridge), name: "fdnViewer")
      }
      let view = WKWebView(frame: .zero, configuration: configuration)
      view.navigationDelegate = context.coordinator
      view.uiDelegate = context.coordinator
      view.isInspectable = false
      view.scrollView.bounces = !loopback
      bridge?.webView = view
      view.load(URLRequest(url: url))
      return view
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {
      context.coordinator.parent = self
      bridge?.webView = uiView
    }
    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
      uiView.configuration.userContentController.removeScriptMessageHandler(forName: "fdnViewer")
      uiView.stopLoading()
      uiView.loadHTMLString("", baseURL: nil)
      uiView.navigationDelegate = nil
      uiView.uiDelegate = nil
    }
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
      var parent: PhoneHumanBrowser
      init(_ parent: PhoneHumanBrowser) { self.parent = parent }
      func allowed(_ url: URL) -> Bool {
        if parent.loopback {
          return url.scheme == "http" && url.host == "127.0.0.1" && url.port == parent.url.port
            && url.user == nil && url.password == nil
        }
        return url.scheme == "https" && url.user == nil && url.password == nil
      }
      func webView(
        _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction
      ) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url, allowed(url) else {
          parent.failure()
          return .cancel
        }
        return .allow
      }
      func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures
      ) -> WKWebView? {
        if let url = navigationAction.request.url, allowed(url) {
          webView.load(navigationAction.request)
        } else {
          parent.failure()
        }
        return nil
      }
    }
  }

  struct PhoneHumanHelpSheet: View {
    let session: MobileSession
    let help: HumanHelp
    @State private var connection = PhoneHumanConnection()
    @State private var started = false
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
      if help.purpose == "sharing" {
        PhoneSharingViewer(session: session, target: help.target, mode: help.mode)
      } else if started {
        VStack(alignment: .leading, spacing: 12) {
          Text(help.title).font(.title2.bold())
          Text("Protected human-only view. No transcript logging.")
            .font(.caption)
          if let failure = failure ?? connection.failure { PhoneError(text: failure) }
          if let url = connection.browser {
            PhoneHumanBrowser(url: url, loopback: true, bridge: connection.browserBridge) {
              connection.failure = "Protected screen navigation was blocked."
            }.id(url)
          } else if let url = connection.humanLink {
            PhoneHumanBrowser(url: url, loopback: false) {
              connection.failure = "Protected sign-in navigation was blocked."
            }.id(url)
          } else {
            HumanTerminalSurface(connection: connection)
          }
          HStack {
            Button(connection.running ? "Disconnect" : "Close") {
              if connection.running { connection.disconnect() } else { dismiss() }
            }
            if connection.running && connection.humanLink == nil {
              Button("Paste") {
                connection.pasteFromSystemClipboard(mode: help.mode)
              }
            }
            Spacer()
          }
        }
        .padding(20)
        .interactiveDismissDisabled(connection.running)
        .onDisappear { connection.disconnect() }
      } else {
        HumanHelpReview(model: session.model, help: help) { fresh, grant in
          let runtime = try session.humanRuntime()
          let assets = Bundle.main.url(forResource: "noVNC", withExtension: nil)?.path
          let mutation = try fresh.opening(grant: grant, assets: assets)
          started = true
          do {
            _ = try await session.model.perform(mutation) { operation in
              try await connection.run(
                runtime: runtime, help: fresh, grant: grant, operation: operation)
            }
          } catch { failure = error.localizedDescription }
        }
      }
    }
  }
  private struct PhoneSharingSelection: Identifiable {
    let id = UUID()
    let target: String
    let mode: String
  }

  struct PhoneSharing: View {
    let session: MobileSession
    @State private var selected: PhoneSharingSelection?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
      NavigationStack {
        ScrollView {
          SharingReview(
            model: session.model, target: session.model.selectedAgentID ?? "", section: .live
          ) { target, mode in
            selected = PhoneSharingSelection(target: target, mode: mode)
          }.padding()
        }
        .navigationTitle("Live sharing")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        .fullScreenCover(item: $selected) { selection in
          PhoneSharingViewer(session: session, target: selection.target, mode: selection.mode)
        }
      }
    }
  }

  struct PhoneSharingViewer: View {
    let session: MobileSession
    let target: String
    let mode: String
    @State private var connection = PhoneHumanConnection()
    @State private var failure: String?
    @State private var showOptions = false
    @State private var busyInput = false
    @Environment(\.dismiss) private var dismiss

    private var sharingQuery: ReadQuery { ReadQuery(.sharing, id: target) }
    private var sessionsQuery: ReadQuery { ReadQuery(.sharingSessions, id: target) }
    private var selection: JSONValue { session.model.resource(sharingQuery).value ?? .null }
    private var mySession: JSONValue? {
      session.model.resource(sessionsQuery).items.first {
        $0["mode"]?.string == mode && $0["requester_id"]?.string == session.model.actor?.id
          && ["consented", "active"].contains($0["state"]?.string ?? "")
      }
    }
    private var inputGranted: Bool {
      if mode == "vnc" && connection.browserBridge.canRequestInput {
        return connection.browserBridge.inputAllowed
      }
      return mySession?["input_granted"]?.boolean == true
    }
    private var inputRequested: Bool {
      if mode == "vnc" && connection.browserBridge.canRequestInput {
        return connection.browserBridge.inputRequested
      }
      return !(mySession?["input_requested_by"]?.string ?? "").isEmpty
    }

    var body: some View {
      NavigationStack {
        VStack(spacing: 0) {
          if let failure = failure ?? connection.failure {
            Text(failure)
              .font(.caption)
              .foregroundStyle(.red)
              .padding(.horizontal, 12)
              .padding(.vertical, 6)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          if mode == "vnc" {
            ZStack {
              Color.black.ignoresSafeArea(edges: .bottom)
              if let url = connection.browser {
                PhoneHumanBrowser(url: url, loopback: true, bridge: connection.browserBridge) {
                  connection.failure = "The sharing viewer could not load."
                }
                .id(url)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
              } else if connection.running {
                ProgressView("Connecting to \(session.model.name(for: target))...")
                  .tint(.white)
                  .foregroundStyle(.white)
              } else {
                ContentUnavailableView(
                  "Screen disconnected",
                  systemImage: "display",
                  description: Text("Tap Close to return to Live sharing."))
              }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
          } else {
            HumanTerminalSurface(connection: connection)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
              .background(Color.black)
          }
        }
        .navigationTitle(
          "\(session.model.name(for: target)) · \(mode == "vnc" ? "Screen" : "Terminal")"
        )
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(connection.running ? "Disconnect" : "Close") {
              if connection.running { connection.disconnect() } else { dismiss() }
            }
          }
          ToolbarItemGroup(placement: .primaryAction) {
            if session.model.actor?.founder == true && connection.running {
              Button {
                Task { await toggleInput() }
              } label: {
                Label(
                  inputGranted ? "Release" : (inputRequested ? "Waiting..." : "Input"),
                  systemImage: inputGranted ? "hand.tap.fill" : "hand.tap")
              }
              .tint(inputGranted ? .green : .accentColor)
              .disabled(busyInput || (mode == "tmux" && mySession == nil))

              Button {
                connection.pasteFromSystemClipboard(mode: mode)
              } label: {
                Label("Paste", systemImage: "doc.on.clipboard")
              }
              .disabled(!inputGranted)
            }
            Button {
              showOptions = true
            } label: {
              Label("Options", systemImage: "slider.horizontal.3")
            }
          }
        }
        .sheet(isPresented: $showOptions) {
          NavigationStack {
            ScrollView {
              SharingReview(model: session.model, target: target, section: .viewer) { _, _ in }
                .padding()
            }
            .navigationTitle("Sharing options")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
              ToolbarItem(placement: .confirmationAction) {
                Button("Done") { showOptions = false }
              }
            }
          }
        }
        .interactiveDismissDisabled(connection.running)
        .task {
          do {
            let runtime = try session.humanRuntime()
            var body: [String: JSONValue] = ["mode": .string(mode)]
            if mode == "vnc" {
              guard let assets = Bundle.main.url(forResource: "noVNC", withExtension: nil) else {
                throw CLIFailure.invalid("This build lacks its bundled trusted VNC viewer.")
              }
              body["assets_dir"] = .string(assets.path)
            }
            _ = try await session.model.perform(
              Mutation(.sharingOpen, target: target, body: .object(body)), notifyOnSuccess: false
            ) { operation in
              try await connection.runSharing(
                runtime: runtime, target: target, mode: mode, operation: operation)
            }
          } catch { failure = error.localizedDescription }
        }
        .task(id: connection.running) {
          guard connection.running else { return }
          while !Task.isCancelled && connection.running {
            await session.model.load(sharingQuery)
            if mode != "vnc" || showOptions || !connection.browserBridge.canRequestInput {
              await session.model.load(sessionsQuery)
            }
            let delayMs =
              (mode == "vnc" && connection.browser != nil && !showOptions) ? 10_000 : 1_500
            try? await Task.sleep(for: .milliseconds(delayMs))
          }
        }
        .onChange(of: showOptions) { _, opened in
          if opened && connection.running {
            Task {
              await session.model.load(sharingQuery)
              await session.model.load(sessionsQuery)
            }
          }
        }
        .onDisappear { connection.disconnect() }
      }
    }

    private func toggleInput() async {
      failure = nil
      if mode == "vnc" && connection.browserBridge.canRequestInput {
        let wantEnable = !(inputGranted || inputRequested)
        connection.browserBridge.setInput(wantEnable)
        return
      }
      busyInput = true
      defer { busyInput = false }
      do {
        await session.model.load(sharingQuery)
        await session.model.load(sessionsQuery)
        let release = inputGranted || inputRequested
        if !release && mode == "tmux" {
          let currentTermID = selection["terminal_id"]?.string ?? ""
          let terminals = selection["terminals"]?.array ?? []
          let currentTerm = terminals.first { $0.id == currentTermID }
          if currentTerm?["can_input"]?.boolean != true,
            let inputCapable = terminals.first(where: { $0["can_input"]?.boolean == true }),
            let nextID = inputCapable.id
          {
            _ = try await session.model.perform(
              Mutation(
                .sharingSelect, target: target,
                body: .object([
                  "mode": .string("tmux"),
                  "resource_id": .string(nextID),
                  "protected": .bool(selection["protected"]?.boolean ?? false),
                  "reason": .string("Switch to input-capable shell terminal for Founder input"),
                ]),
                revision: selection["revision"]?.integer))
            await session.model.load(sharingQuery)
            await session.model.load(sessionsQuery)
          }
        }
        guard let live = mySession, let sid = live.id else {
          throw CLIFailure.invalid(
            "Wait a moment for the sharing session to become active, then retry.")
        }
        _ = try await session.model.perform(
          Mutation(
            release ? .sharingReleaseInput : .sharingInput,
            target: sid,
            revision: live["revision"]?.integer))
        await session.model.load(sessionsQuery)
      } catch {
        failure = error.localizedDescription
      }
    }
  }
#endif
