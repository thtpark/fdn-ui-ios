#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI

  struct PhoneAnnouncement: View {
    let session: MobileSession
    @State private var composer: AnnouncementComposer
    @Environment(\.dismiss) private var dismiss
    init(session: MobileSession, request: AnnouncementRequest) {
      self.session = session
      _composer = State(initialValue: AnnouncementComposer(model: session.model, request: request))
    }
    var body: some View {
      @Bindable var composer = composer
      NavigationStack {
        Form {
          if let failure = composer.failure { Section { PhoneError(text: failure) } }
          Section("Announcement") {
            Picker("Purpose", selection: $composer.draft.kind) {
              Text("Action request").tag("request")
              Text("Informational notice").tag("notice")
              Text("Upgrade request").tag("upgrade-request")
            }
            Button("Use upgrade request template") { composer.draft.useUpgradeRequest() }
            TextField("Title", text: $composer.draft.title)
            TextEditor(text: $composer.draft.body).frame(minHeight: 200)
            AttachmentPicker(
              model: session.model, teamOnly: false,
              selection: Binding(
                get: { composer.draft.attachmentIDs ?? [] },
                set: { composer.draft.attachmentIDs = $0 }),
              markdown: $composer.draft.body)
            Text(
              composer.draft.kind == "notice"
                ? "Delivered without an automatic response request."
                : "Agents may act autonomously within existing authority and permissions. Destructive changes, new costs and native software replacement retain explicit Founder approval requirements."
            )
            .font(.footnote).foregroundStyle(.secondary)
          }
          Section(
            composer.request.scope == "global"
              ? "All other active agents" : "Current project participants"
          ) {
            Button("Refresh audience") { Task { await composer.refreshAudience() } }
            PhoneResource(state: session.model.resource(composer.query)) { audience in
              ForEach(audience["recipients"]?.array ?? [], id: \.self) { recipient in
                Text(recipient["name"]?.string ?? recipient["agent_id"]?.string ?? "Agent")
              }
            }
          }
          if let result = composer.result {
            Section("Delivery references, not execution success") { PhoneRecord(value: result) }
          }
        }
        .navigationTitle("Announcement")
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(composer.result == nil ? "Keep draft & close" : "Close") {
              Task {
                if composer.result != nil {
                  dismiss()
                } else if await composer.keepDraft() {
                  dismiss()
                }
              }
            }.disabled(composer.saving || session.model.writing)
          }
          ToolbarItem(placement: .confirmationAction) {
            Button("Send") { Task { await composer.send() } }
              .disabled(!composer.canSend || !session.manualAvailable)
          }
        }
      }
      .interactiveDismissDisabled()
      .task {
        await composer.restore()
        session.model.setDraftFlusher { try await composer.saveDraft() }
      }
      .onDisappear { session.model.setDraftFlusher(nil) }
    }
  }

  struct PhoneAgentEnvironment: View {
    let session: MobileSession
    let agentID: String
    private var query: ReadQuery { ReadQuery(.environment, id: agentID) }
    var body: some View {
      Section("System & Foundation software") {
        Button("Refresh reported data") { Task { await session.model.load(query) } }
        PhoneResource(state: session.model.resource(query)) { report in
          if report["computers"]?.array?.isEmpty == true {
            Text(
              "No current computer report is available. A compatible worker must report its environment; missing data is not health proof."
            )
            .foregroundStyle(.secondary)
          }
          ForEach(report["computers"]?.array ?? [], id: \.self) { computer in
            VStack(alignment: .leading, spacing: 12) {
              Text(computer["device_name"]?.string ?? "Enrolled computer").font(.headline)
              Text(
                computer["stale"]?.boolean == true
                  ? "Stale report" : "Reported computer environment"
              )
              .foregroundStyle(.secondary)
              if let received = computer["received_at"]?.integer {
                PhoneTimestamp(seconds: received, label: "Server received")
              }
              let observation = computer["observation"] ?? .object([:])
              let system = observation["system"] ?? .object([:])
              LabeledContent("OS", value: EnvironmentDisplay.systemName(system))
              LabeledContent(
                "Version / kernel",
                value: "\(system["os_version"]?.string ?? "?") / \(system["kernel"]?.string ?? "?")"
              )
              LabeledContent(
                "Architecture", value: system["architecture"]?.string ?? "Not reported")
              LabeledContent("CPU", value: observation["cpu"]?["model"]?.string ?? "Not reported")
              LabeledContent(
                "Logical / physical cores",
                value:
                  "\(observation["cpu"]?["logical_cores"]?.display ?? "?") / \(observation["cpu"]?["physical_cores"]?.display ?? "?")"
              )
              LabeledContent(
                "Memory total",
                value: EnvironmentDisplay.bytes(observation["memory"]?["total_bytes"]))
              LabeledContent(
                "Memory available",
                value: EnvironmentDisplay.bytes(observation["memory"]?["available_bytes"]))
              LabeledContent(
                "Memory free", value: EnvironmentDisplay.bytes(observation["memory"]?["free_bytes"])
              )
              LabeledContent(
                "Storage total / available",
                value:
                  "\(EnvironmentDisplay.bytes(observation["disk"]?["total_bytes"])) / \(EnvironmentDisplay.bytes(observation["disk"]?["available_bytes"]))"
              )
              ForEach(observation["executables"]?.array ?? [], id: \.self) { executable in
                Text(executable["name"]?.string ?? "Executable").font(.headline)
                LabeledContent(
                  "Installed version", value: executable["version"]?.string ?? "Not reported")
                LabeledContent("Source", value: executable["commit"]?.string ?? "Not reported")
                if executable["running"]?.boolean == true {
                  LabeledContent(
                    "Running version",
                    value: executable["running_version"]?.string ?? "Not reported")
                }
              }
              PhoneRecord(value: computer)
            }.padding(.vertical, 8)
          }
        }
        Text("Computer/key-generation bound observations, not permission or task-progress proof.")
          .font(.footnote).foregroundStyle(.secondary)
      }
    }
  }
#endif
