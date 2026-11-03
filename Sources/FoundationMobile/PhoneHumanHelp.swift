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
  private final class HumanTerminal: TerminalView {
    override func copy(_ sender: Any?) {}
    override func paste(_ sender: Any?) {}
  }

  @MainActor @Observable
  private final class PhoneHumanConnection: NSObject, @preconcurrency TerminalViewDelegate {
    let terminal = HumanTerminal(frame: .zero)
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
    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {}
    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) {}
    func clipboardCopy(source: TerminalView, content: Data) {}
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
    let failure: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> WKWebView {
      let configuration = WKWebViewConfiguration()
      configuration.websiteDataStore = .nonPersistent()
      configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
      let view = WKWebView(frame: .zero, configuration: configuration)
      view.navigationDelegate = context.coordinator
      view.uiDelegate = context.coordinator
      view.isInspectable = false
      view.load(URLRequest(url: url))
      return view
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
      uiView.stopLoading()
      uiView.loadHTMLString("", baseURL: nil)
      uiView.navigationDelegate = nil
      uiView.uiDelegate = nil
    }
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
      let parent: PhoneHumanBrowser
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
          Text("Protected human-only view. No clipboard transfer or transcript logging.")
            .font(.caption)
          if let failure = failure ?? connection.failure { PhoneError(text: failure) }
          if let url = connection.browser {
            PhoneHumanBrowser(url: url, loopback: true) {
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
            Spacer()
            if connection.running { ProgressView() }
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
          SharingReview(model: session.model, target: session.model.selectedAgentID ?? "") {
            target, mode in
            selected = PhoneSharingSelection(target: target, mode: mode)
          }.padding()
        }
        .navigationTitle("Live sharing")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        .sheet(item: $selected) { selection in
          PhoneSharingViewer(session: session, target: selection.target, mode: selection.mode)
        }
      }
    }
  }

  private struct PhoneSharingViewer: View {
    let session: MobileSession
    let target: String
    let mode: String
    @State private var connection = PhoneHumanConnection()
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
      NavigationStack {
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            Text(
              "Founder-only human viewer. Execution continues; input requires an explicit task-safe handoff."
            )
            .font(.caption).foregroundStyle(.secondary)
            if let failure = failure ?? connection.failure { Text(failure).foregroundStyle(.red) }
            if let url = connection.browser {
              PhoneHumanBrowser(url: url, loopback: true) {
                connection.failure = "The sharing viewer could not load."
              }
              .frame(minHeight: 420)
            }
            if mode == "tmux" { HumanTerminalSurface(connection: connection).frame(minHeight: 360) }
            SharingReview(model: session.model, target: target, allowsOpening: false) { _, _ in }
          }.padding()
        }
        .navigationTitle(mode == "vnc" ? "Selected screen" : "Selected terminal")
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(connection.running ? "Disconnect" : "Close") {
              if connection.running { connection.disconnect() } else { dismiss() }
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
        .onDisappear { connection.disconnect() }
      }
    }
  }
#endif
