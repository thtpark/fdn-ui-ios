import FoundationMobile
import SwiftUI

@main
struct FoundationApp: App {
  @State private var session = MobileSession(
    preview: ProcessInfo.processInfo.arguments.contains("--preview"))

  var body: some Scene {
    WindowGroup { FoundationMobileView(session: session) }
  }
}
