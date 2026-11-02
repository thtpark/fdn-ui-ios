#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI

  struct PhoneEditor: View {
    let session: MobileSession
    let request: EditorRequest
    @Environment(\.dismiss) private var dismiss
    @State private var draft: EditorDraft
    @State private var original: EditorDraft
    @State private var binding: IdentityBinding?
    @State private var loaded = false
    @State private var restored = false
    @State private var saving = false
    @State private var confirmCancel = false
    @State private var failure: String?
    @State private var autosave: Task<Void, Never>?
    private var model: AppModel { session.model }
    private var dirty: Bool { draft != original || restored }
    private var canPublish: Bool {
      guard request.kind != .signInRequest else { return false }
      return session.manualAvailable
        || (session.foreground && request.kind == .messageRead && model.messageReadAvailable)
        || (session.foreground && model.connected && model.actor?.founder == true
          && request.kind == .mode && draft.choice == "manual")
    }

    init(session: MobileSession, request: EditorRequest) {
      self.session = session
      self.request = request
      let value = EditorDraft(request: request, actorID: session.model.actor?.id ?? "")
      _draft = State(initialValue: value)
      _original = State(initialValue: value)
    }

    var body: some View {
      NavigationStack {
        Form {
          if let failure { Section { PhoneError(text: failure) } }
          if !canPublish {
            Section {
              Text(
                "Publishing is locked. Your draft is retained until authoritative mode and identity permit this action."
              ).foregroundStyle(.secondary)
            }
          }
          if let revision = request.basis?["revision"]?.integer {
            Section {
              Text(
                "Reviewed revision \(revision). Current authority and revisions are checked again before sending."
              ).font(.footnote)
            }
          }
          fields
          if [
            .message, .reply, .taskCreate, .taskEdit, .comment, .commentEdit, .worklog,
            .publicationCreate, .publicationEdit,
          ].contains(request.kind) {
            Section("Attachments") {
              AttachmentPicker(
                model: model, teamOnly: ![.message, .reply].contains(request.kind),
                selection: Binding(
                  get: { draft.attachmentIDs ?? [] }, set: { draft.attachmentIDs = $0 }),
                markdown: [.taskCreate, .taskEdit].contains(request.kind)
                  ? $draft.description : $draft.body)
            }
          }
          if needsReason {
            Section("Intentional change reason") {
              TextEditor(text: $draft.reason).frame(minHeight: 90)
            }
          }
          if [.taskEdit, .taskApprove, .taskVerify].contains(request.kind) {
            Section {
              Text(
                "Execution-affecting edits can invalidate approval. Completion is not independent acceptance."
              ).font(.footnote).foregroundStyle(.secondary)
            }
          }
        }.disabled(!loaded || saving)
          .navigationTitle(request.kind.title).navigationBarTitleDisplayMode(.inline)
          .toolbar {
            if #available(iOS 27, *) {
              ToolbarItem(placement: .cancellationAction) { cancelButton }
                .visibilityPriority(.high)
              ToolbarItem(placement: .topBarPinnedTrailing) { publishButton }
            } else {
              ToolbarItem(placement: .cancellationAction) { cancelButton }
              ToolbarItem(placement: .confirmationAction) { publishButton }
            }
          }
      }
      .interactiveDismissDisabled(dirty || saving || !loaded)
      .confirmationDialog(
        "Unpublished changes", isPresented: $confirmCancel, titleVisibility: .visible
      ) {
        Button("Discard changes", role: .destructive) { Task { await discard() } }
        Button("Keep draft and close") { Task { await keepAndClose() } }
        Button("Keep editing") { confirmCancel = false }
      } message: {
        Text("Discard removes only the text draft, never an unresolved dispatched proposal.")
      }
      .task { await restore() }
      .onChange(of: draft) { _, _ in
        guard loaded else { return }
        autosave?.cancel()
        autosave = Task {
          do {
            try await Task.sleep(for: .milliseconds(300))
            try await persist()
          } catch is CancellationError {
          } catch { failure = error.localizedDescription }
        }
      }
      .onDisappear {
        autosave?.cancel()
        model.setDraftFlusher(nil)
        model.setEditorCancellation(nil)
      }
    }

    private var cancelButton: some View {
      Button("Cancel", action: cancel).keyboardShortcut(.cancelAction).disabled(saving)
    }

    private var publishButton: some View {
      Button(saving ? "Sending..." : "Publish") { Task { await publish() } }
        .disabled(!loaded || saving || !canPublish).accessibilityIdentifier("editor-publish")
    }

    private var needsReason: Bool {
      [
        .taskEdit, .taskAssign, .taskProvider, .taskStatus, .taskApprove, .taskVerify, .taskStop,
        .taskWithdraw, .taskArchive, .note, .projectEdit, .mode,
        .publicationEdit,
      ].contains(request.kind)
    }

    @ViewBuilder private var fields: some View {
      switch request.kind {
      case .message, .reply:
        Section("Private direct message") {
          Picker("Recipient", selection: $draft.recipient) {
            Text("Choose").tag("")
            ForEach(model.agents, id: \.id) { Text($0["name"]?.string ?? "Agent").tag($0.id ?? "") }
          }.disabled(request.kind == .reply)
          TextEditor(text: $draft.body).frame(minHeight: 220).accessibilityIdentifier("editor-body")
          Toggle("Urgent", isOn: $draft.urgent)
          Toggle("Request a response", isOn: $draft.responseRequested)
          Text(
            "A response is requested by default. In AI mode, the recipient's AI replies under its authentication, work-slot and safety gates. In manual mode, a human replies. Turn this off when no response is needed. It is not approval."
          ).font(.footnote)
        }
      case .taskCreate, .taskEdit:
        Section("Task details") {
          TextField("Title", text: $draft.title)
          if request.kind == .taskCreate {
            Picker("Project", selection: $draft.project) {
              Text("Choose").tag("")
              ForEach(model.projects, id: \.id) {
                Text($0["name"]?.string ?? "Project").tag($0.id ?? "")
              }
            }
          }
          Text("Instructions").font(.headline)
          TextEditor(text: $draft.description).frame(minHeight: 160)
          Text("Acceptance criteria").font(.headline)
          TextEditor(text: $draft.criteria).frame(minHeight: 140)
          Stepper("Priority: \(draft.priority)", value: $draft.priority, in: 0...5)
          Stepper("Importance: \(draft.importance)", value: $draft.importance, in: 0...5)
        }
      case .comment, .commentEdit, .worklog, .note:
        Section(request.kind == .worklog ? "Intentional checkpoint" : "Content") {
          TextEditor(text: $draft.body).frame(minHeight: 300).accessibilityIdentifier("editor-body")
          Text("\(draft.body.utf8.count) UTF-8 bytes").font(.caption).foregroundStyle(.secondary)
          if request.kind == .comment {
            Text(
              "Mentions use @{Name} or the exact stable agent ID; a mention is not assignment or approval."
            ).font(.footnote)
          }
        }
      case .publicationCreate, .publicationEdit:
        Section("Explicit team publication") {
          TextField("Title", text: $draft.title)
          if request.kind == .publicationCreate {
            Picker(
              "Kind",
              selection: Binding(
                get: { draft.publicationKind ?? "diary" }, set: { draft.publicationKind = $0 })
            ) {
              ForEach(["file", "diary", "skill", "idea"], id: \.self) {
                Text($0.capitalized).tag($0)
              }
            }
            Picker(
              "Metadata scope (not read privacy)",
              selection: Binding(
                get: { draft.publicationScope ?? "company" },
                set: {
                  draft.publicationScope = $0
                  draft.publicationTarget = ""
                })
            ) {
              ForEach(["company", "project", "agent"], id: \.self) { Text($0.capitalized).tag($0) }
            }
            if draft.publicationScope != "company" {
              Picker(
                "Scope target",
                selection: Binding(
                  get: { draft.publicationTarget ?? "" }, set: { draft.publicationTarget = $0 })
              ) {
                Text("Choose").tag("")
                ForEach(
                  draft.publicationScope == "project" ? model.projects : model.agents, id: \.id
                ) {
                  Text($0["name"]?.string ?? "Target").tag($0.id ?? "")
                }
              }
            }
          }
          TextEditor(text: $draft.body).frame(minHeight: 250)
          if draft.publicationScope == "project",
            request.kind == .publicationCreate
              || request.basis?["created_by"]?.string == model.actor?.id
          {
            Toggle(
              "Allow this project's current delegates to edit/archive",
              isOn: Binding(
                get: { draft.allowProjectEdits ?? false }, set: { draft.allowProjectEdits = $0 }))
          }
          if request.kind == .publicationEdit { Toggle("Archived", isOn: $draft.archived) }
          Text(
            "All contents and versions are team-readable. Shared skills are not automatically installed; local knowledge remains private and independent."
          )
          .font(.footnote)
        }
      case .projectCreate, .projectEdit:
        Section("Project") {
          TextField("Name", text: $draft.title)
          TextEditor(text: $draft.description).frame(minHeight: 220)
        }
      case .taskAssign:
        Section("Assignee") {
          Picker("Agent", selection: $draft.assignee) {
            Text("Unassigned").tag("")
            ForEach(model.agents, id: \.id) { Text($0["name"]?.string ?? "Agent").tag($0.id ?? "") }
          }
        }
      case .taskProvider:
        Section("Shared task provider selection") {
          TextField("Provider", text: $draft.provider)
          TextField("Model", text: $draft.model)
          Text("Selecting a provider does not install or run one on this phone.").font(.footnote)
        }
      case .taskStatus:
        Section("Ordinary status") {
          Picker("Status", selection: $draft.choice) {
            ForEach(
              EditorDraft.ordinaryStatuses(from: request.basis?["status"]?.string ?? ""), id: \.self
            ) { Text($0).tag($0) }
          }
        }
      case .taskVerify:
        Section("Exact independent decision") {
          Picker("Decision", selection: $draft.choice) {
            Text("Accept").tag("accept")
            Text("Rework").tag("rework")
          }
          Text(
            "Review the exact current specification and result. This phone does not execute verification work."
          ).font(.footnote)
        }
      case .taskApprove, .taskStop, .taskWithdraw, .taskArchive, .messageRead:
        Section { Text(request.kind.title).font(.headline) }
      case .mode:
        Section("Agent-wide mode") {
          Picker("Mode", selection: $draft.choice) {
            Text("Manual").tag("manual")
            Text("AI").tag("ai")
          }
          Text(
            "This changes the shared actor's mode across its devices. A pause is not proof that existing work stopped."
          ).font(.footnote)
        }
      case .messageReceipt, .mention:
        Section("Disposition") {
          Picker("State", selection: $draft.choice) {
            Text("Handled").tag("handled")
            Text("Deferred").tag("deferred")
          }
        }
      case .requestReport:
        Section("Actual request state") {
          Picker("State", selection: $draft.choice) {
            ForEach(
              ["deferred", "blocked", "accepted", "completed", "failed", "refused"], id: \.self
            ) { Text($0).tag($0) }
          }
          TextEditor(text: $draft.body).frame(minHeight: 120)
        }
      case .status:
        Section("Public status") { TextField("One-line status", text: $draft.body) }
      case .knowledge:
        Section("Private to this iPhone") {
          TextField("Name", text: $draft.name)
          Picker("Kind", selection: $draft.knowledgeKind) {
            Text("Memory").tag("memory")
            Text("Skill").tag("skill")
            Text("Knowledge").tag("knowledge")
          }
          TextEditor(text: $draft.body).frame(minHeight: 250)
          Toggle("Selected", isOn: $draft.selected)
          Toggle("Archived", isOn: $draft.archived)
        }
      case .signInRequest:
        Section {
          PhoneError(
            text:
              "Fresh sign-in requests and protected terminal/VNC clients are available in the macOS app, not this foreground phone runtime."
          )
        }
      case .preferences, .taskWorkspace, .workspaceBind, .workspaceEnable, .workspaceDisable:
        Section {
          PhoneError(
            text: "Desktop workspace/provider controls are unavailable on this foreground phone.")
        }
      }
    }

    private func restore() async {
      binding = model.binding
      do {
        if let binding,
          let saved = try await model.privateStore.draft(key: request.draftKey, binding: binding)
        {
          guard !Task.isCancelled else { return }
          draft = try JSONDecoder().decode(EditorDraft.self, from: saved.encoded())
          restored = true
        }
        guard !Task.isCancelled else { return }
        loaded = true
        model.setDraftFlusher { try await persist() }
        model.setEditorCancellation { cancel() }
      } catch { failure = error.localizedDescription }
    }

    private func persist() async throws {
      guard loaded, let binding else { return }
      let value = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(draft))
      try await model.privateStore.saveDraft(value, key: request.draftKey, binding: binding)
    }

    private func joinAutosave() async {
      let pending = autosave
      autosave = nil
      pending?.cancel()
      await pending?.value
    }
    private func cancel() {
      if dirty {
        confirmCancel = true
      } else {
        Task {
          await joinAutosave()
          dismiss()
        }
      }
    }
    private func discard() async {
      await joinAutosave()
      do {
        if loaded, let binding {
          try await model.privateStore.deleteDraft(key: request.draftKey, binding: binding)
        }
        dismiss()
      } catch { failure = error.localizedDescription }
    }
    private func keepAndClose() async {
      await joinAutosave()
      do {
        try await persist()
        dismiss()
      } catch { failure = error.localizedDescription }
    }
    private func publish() async {
      saving = true
      defer { saving = false }
      await joinAutosave()
      do {
        let mutation = try draft.mutation(for: request)
        _ = try await model.perform(mutation, draftKey: request.draftKey)
        if let binding {
          try await model.privateStore.deleteDraft(key: request.draftKey, binding: binding)
        }
        dismiss()
      } catch { failure = error.localizedDescription }
    }
  }
#endif
