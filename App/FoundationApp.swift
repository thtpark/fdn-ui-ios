import FoundationMobile
import SwiftUI

@main
struct FoundationApp: App {
  @State private var session: MobileSession

  init() {
    MobileSession.registerBackgroundTasksIfNeeded()
    _session = State(
      initialValue: MobileSession(
        preview: ProcessInfo.processInfo.arguments.contains("--preview")))
  }

  var body: some Scene {
    WindowGroup { FoundationMobileView(session: session) }
  }
}
