#if os(iOS)
  import FoundationCore
  import SwiftUI
  import UniformTypeIdentifiers

  struct PublicIdentityDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
      guard let data = configuration.file.regularFileContents, data.count <= 1_048_576 else {
        throw CLIFailure.invalid("Public identity document is missing or oversized.")
      }
      self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
      FileWrapper(regularFileWithContents: data)
    }
  }

  struct PhoneConnection: View {
    @Bindable var session: MobileSession
    @State private var exporting = false
    @State private var importing = false
    @State private var pendingProfile: ProfileReview?
    @State private var fileError: String?

    var body: some View {
      Form {
        if let error = session.setupError {
          Section { PhoneError(text: error).accessibilityIdentifier("setup-error") }
        }
        Section("This foreground device") {
          Text(
            session.preview
              ? "Preview only - no identity or network is used."
              : "This app embeds the CLI and limited service host. It does not use a Mac relay or borrow another device's keys."
          )
          .font(.callout)
          if let actor = session.model.actor {
            Text("Connected actor: \(session.model.name(for: actor.id))")
          }
          if let binding = session.model.binding {
            Text("Device: \(binding.deviceID)").font(.caption).textSelection(.enabled)
          }
          Button(session.busy ? "Connecting..." : "Connect foreground runtime") {
            Task { await session.connect() }
          }
          .disabled(session.busy || session.model.connected || !session.foreground)
          Button("Disconnect", role: .destructive) { Task { await session.disconnect() } }
            .disabled(!session.model.connected || session.busy)
        }
        if !session.preview {
          Section("Prepare independent phone keys") {
            TextField("Device name", text: $session.deviceName)
            Button("Prepare signed public request") { Task { await session.prepareIdentity() } }
              .disabled(session.busy || session.model.connected || !session.foreground)
            if session.publicRequest != nil {
              Button("Export public request") { exporting = true }
            }
            Text(
              "Share only this signed public request with an authorized Founder through an approved channel. Founder registers it as an additional device and returns the approved public profile. Private keys never leave this app."
            )
            .font(.footnote).foregroundStyle(.secondary)
            Text(
              "No timed request expiry is asserted here. Fresh-key recovery, revocation or a changed prepared request invalidates the corresponding profile."
            )
            .font(.footnote).foregroundStyle(.secondary)
          }
          Section("Approved public profile") {
            Button("Import approved profile") { importing = true }
              .disabled(session.busy || session.model.connected || !session.foreground)
            Text(
              "Verify the host and device through your approved Founder handoff. Import pins SSH host keys and the public CA, then performs signed activation. This does not register a new actor or grant authority."
            )
            .font(.footnote).foregroundStyle(.secondary)
          }
        }
        if let error = session.model.connectionError { Section { PhoneError(text: error) } }
        if let fileError { Section { PhoneError(text: fileError) } }
        if let status = session.runtimeStatus {
          Section { PhoneRecord(value: status, title: "Actual local foreground state") }
        }
        Section("Platform boundary") {
          Text(
            "Connections close while inactive or backgrounded. Drafts and exact unresolved proposals are retained; no inference, native control or uncertain write is automatically retried."
          )
          Text(
            "Physical-device enrollment, signing and production qualification remain separate from this development app."
          )
        }
      }.navigationTitle("Connection").navigationBarTitleDisplayMode(.inline)
        .fileExporter(
          isPresented: $exporting,
          document: PublicIdentityDocument(data: session.publicRequest ?? Data()),
          contentType: .json, defaultFilename: "Foundation-public-identity-request"
        ) { result in
          if case .failure(let error) = result { fileError = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
          Task {
            do { try await reviewProfile(result.get()) } catch {
              fileError = error.localizedDescription
            }
          }
        }
        .modifier(ProfileConfirmation(session: session, review: $pendingProfile))
    }

    private func reviewProfile(_ url: URL) async throws {
      let data = try await Task.detached(priority: .userInitiated) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        do {
          var data = Data()
          while let chunk = try file.read(upToCount: min(65_536, 1_048_577 - data.count)),
            !chunk.isEmpty
          {
            data.append(chunk)
            guard data.count <= 1_048_576 else {
              throw CLIFailure.invalid("Approved profile exceeds 1 MiB.")
            }
          }
          try file.close()
          return data
        } catch {
          do { try file.close() } catch {
            throw CLIFailure(
              code: "storage",
              message: "Approved profile input failed and its read handle could not be closed.")
          }
          throw error
        }
      }.value
      let value = try JSONDecoder().decode(JSONValue.self, from: data)
      guard let host = value["ssh_host"]?.string,
        host.range(of: "^[A-Za-z0-9_.:\\[\\]-]{1,253}$", options: .regularExpression) != nil,
        let device = value["identity"]?["device_id"]?.string,
        device.range(of: "^[A-Za-z0-9_-]{1,128}$", options: .regularExpression) != nil
      else { throw CLIFailure.invalid("Choose an approved public Founder-device profile.") }
      pendingProfile = ProfileReview(data: data, host: host, device: device)
    }
  }

  private struct ProfileReview {
    let data: Data
    let host: String
    let device: String
  }

  private struct ProfileConfirmation: ViewModifier {
    let session: MobileSession
    @Binding var review: ProfileReview?
    func body(content: Content) -> some View {
      if #available(iOS 27, *) {
        content.confirmationDialog(
          "Pin this approved public profile?", item: $review, titleVisibility: .visible
        ) {
          actions($0)
        } message: {
          message($0)
        }
      } else {
        content.confirmationDialog(
          "Pin this approved public profile?",
          isPresented: Binding(get: { review != nil }, set: { if !$0 { review = nil } }),
          titleVisibility: .visible, presenting: review
        ) {
          actions($0)
        } message: {
          message($0)
        }
      }
    }

    @ViewBuilder private func actions(_ profile: ProfileReview) -> some View {
      Button("Pin profile and activate") {
        Task { await session.importProfile(profile.data) }
        review = nil
      }
      Button("Cancel", role: .cancel) { review = nil }
    }

    private func message(_ profile: ProfileReview) -> some View {
      Text(
        "Host: \(profile.host)\nDevice: \(profile.device)\nProceed only after verifying the approved Founder handoff."
      )
    }
  }
#endif
