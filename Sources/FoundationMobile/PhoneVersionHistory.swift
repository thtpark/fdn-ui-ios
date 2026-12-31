#if os(iOS)
  import FoundationMedia
  import SwiftUI

  struct PhoneVersionHistory: View {
    let session: MobileSession
    @State private var ready = false

    var body: some View {
      Group {
        if ready {
          VersionHistoryBrowser(model: session.model)
        } else {
          ProgressView("Opening history…")
        }
      }
      .navigationTitle("Version history")
      .navigationBarTitleDisplayMode(.inline)
      .task {
        await session.prepareOffline()
        if !Task.isCancelled { ready = true }
      }
    }
  }
#endif
