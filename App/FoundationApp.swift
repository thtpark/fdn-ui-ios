import FoundationMobile
import SwiftUI

@main
struct FoundationApp: App {
  @State private var session: MobileSession

  init() {
    MobileSession.registerBackgroundTasksIfNeeded()
    let args = ProcessInfo.processInfo.arguments
    let page: String? = {
      guard let idx = args.firstIndex(of: "--screenshot-page"), idx + 1 < args.count else {
        return nil
      }
      return args[idx + 1]
    }()
    _session = State(
      initialValue: MobileSession(
        preview: args.contains("--preview"),
        screenshots: args.contains("--screenshots"),
        transferFixture: args.contains("--transfer-fixture"),
        screenshotPage: page))
  }

  var body: some Scene {
    WindowGroup { FoundationMobileView(session: session) }
  }
}
