#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI
  import UIKit

  struct PhoneEditor: View {
    let session: MobileSession
    let request: EditorRequest
    @Environment(\.dismiss) private var dismiss
    @State private var state: PhoneEditorState
    @State private var confirmCancel = false
    @State private var confirmClear = false
    @State private var modelOptions: AuthenticatedModelOptions?
    @State private var modelComputer = ""
    @State private var modelOptionsFailure: String?
    @State private var modelUptime = ProcessInfo.processInfo.systemUptime
    private var model: AppModel { session.model }
    private var activeRequest: EditorRequest { state.activeRequest }
    private var dirty: Bool { state.dirty }
    private var modePermitsPublish: Bool {
      state.modeAndIdentityPermitPublish(modelSelectionAllowed: modelSelectionAllowed)
    }
    private var canPublish: Bool {
      state.canPublish(modelSelectionAllowed: modelSelectionAllowed)
    }
    private var needsModelOptions: Bool {
      [.preferences, .taskAssign, .taskProvider, .taskCreate].contains(activeRequest.kind)
    }
    private var modelTarget: String {
      switch activeRequest.kind {
      case .preferences: activeRequest.target.isEmpty ? model.actor?.id ?? "" : activeRequest.target
      case .taskAssign: state.draft.assignee
      case .taskProvider: activeRequest.basis?["assignee_id"]?.string ?? ""
      default: ""
      }
    }
    private var modelProviders: [AuthenticatedModelProvider] {
      modelOptions?.providers(on: modelComputer, uptime: modelUptime) ?? []
    }
    private var modelSelectionAllowed: Bool {
      guard needsModelOptions, !state.draft.provider.isEmpty else { return true }
      guard let modelOptions, modelOptions.agentID == modelTarget else { return false }
      return
        (try? modelOptions.binding(
          for: modelComputer, provider: state.draft.provider, model: state.draft.model,
          uptime: modelUptime))
        != nil
    }

    init(session: MobileSession, request: EditorRequest) {
      self.session = session
      self.request = request
      _state = State(initialValue: PhoneEditorState(session: session, request: request))
    }

    static func unavailableExplanation(for kind: EditorKind) -> String? {
      switch kind {
      case .taskWorkspace, .workspaceBind, .workspaceEnable, .workspaceDisable:
        PhoneEditorUnavailableReason.desktopWorkspace.explanation
      case .responsibilityCreate, .responsibilityEdit:
        PhoneEditorUnavailableReason.responsibility.explanation
      case .message, .reply, .messageRead, .messageReceipt, .requestReport,
        .taskCreate, .taskEdit, .taskRecurrence, .taskRecurrenceReconcile, .taskAssign,
        .taskProvider, .taskStatus, .taskApprove, .taskVerify, .taskStop, .taskWithdraw,
        .taskArchive, .comment, .commentEdit, .worklog, .note, .knowledge, .projectCreate,
        .projectEdit, .status, .mode, .preferences, .mention, .signInRequest, .modelRequest,
        .usageReset, .publicationCreate, .publicationEdit:
        nil
      }
    }

    var body: some View {
      @Bindable var state = state
      NavigationStack {
        Form {
          if let failure = state.failure, failure != state.unavailableExplanation {
            Section { PhoneError(text: failure).accessibilityIdentifier("editor-error") }
          }
          if state.hasUnresolvedDraft {
            Section {
              PhoneError(
                text:
                  "This draft has an unresolved dispatched action. Publishing a replacement is locked until the original proposal is reconciled in Diagnostics."
              )
            }
          }
          if activeRequest.kind == .note && state.needsNoteReconciliation {
            noteReconciliationSection
          }
          if !state.isUnavailableOnPhone && !modePermitsPublish {
            Section {
              Text(
                "Publishing is locked. Your draft is retained until authoritative mode and identity permit this action."
              ).foregroundStyle(.secondary)
            }
          }
          if !state.isUnavailableOnPhone, let revision = activeRequest.reviewedRevision {
            Section {
              Text("Based on revision \(revision)").font(.footnote)
                .accessibilityIdentifier("editor-basis-revision")
            }
          } else if activeRequest.kind == .note && state.needsNoteReconciliation {
            Section {
              Text("Original draft revision unknown").font(.footnote).foregroundStyle(.secondary)
                .accessibilityIdentifier("editor-basis-revision")
            }
          }
          fields
          if [
            .message, .reply, .taskCreate, .taskEdit, .comment, .commentEdit, .worklog,
            .publicationCreate, .publicationEdit,
          ].contains(activeRequest.kind) {
            Section {
              AttachmentPicker(
                model: model, teamOnly: ![.message, .reply].contains(activeRequest.kind),
                selection: Binding(
                  get: { state.draft.attachmentIDs ?? [] },
                  set: { state.draft.attachmentIDs = $0 }),
                markdown: [.taskCreate, .taskEdit].contains(activeRequest.kind)
                  ? $state.draft.description : $state.draft.body)
            }
          }
          if needsReason {
            Section("Change reason") {
              TextEditor(text: $state.draft.reason).frame(minHeight: 90)
                .accessibilityLabel("Change reason")
                .accessibilityIdentifier("editor-change-reason")
            }
          }
          if activeRequest.kind == .taskEdit {
            Section {
              Text(
                "Specification edits invalidate prior approval; priority and importance updates preserve readiness."
              ).font(.footnote).foregroundStyle(.secondary)
            }
          }
        }.disabled(!state.loaded || state.saving)
          .scrollDismissesKeyboard(.interactively)
          .navigationTitle(activeRequest.kind.title).navigationBarTitleDisplayMode(.inline)
          .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
              Button("Cancel", action: cancel).disabled(state.saving)
                .accessibilityIdentifier("editor-keyboard-cancel")
              Spacer()
              Button("Done") {
                UIApplication.shared.sendAction(
                  #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
              }
              .accessibilityIdentifier("editor-keyboard-done")
            }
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
      .interactiveDismissDisabled(dirty || state.saving || !state.loaded)
      .alert("Unpublished changes", isPresented: $confirmCancel) {
        Button("Discard changes", role: .destructive) {
          Task { if await state.discard() { dismiss() } }
        }
        Button("Keep draft and close") {
          Task { if await state.keepAndClose() { dismiss() } }
        }
        Button("Keep editing", role: .cancel) { confirmCancel = false }
      } message: {
        Text("Discard removes only the text draft, never an unresolved dispatched proposal.")
      }
      .alert("Clear shared notes?", isPresented: $confirmClear) {
        Button("Clear notes", role: .destructive) {
          state.draft.body = ""
          Task { await publish() }
        }
        Button("Keep editing", role: .cancel) { confirmClear = false }
          .accessibilityIdentifier("clear-notes-cancel")
      } message: {
        Text("Publishes an empty document at the reviewed revision.")
      }
      .task {
        await state.restore()
        model.setEditorCancellation { cancel() }
      }
      .onChange(of: state.draft) { _, _ in
        state.scheduleAutosave()
      }
      .onDisappear {
        state.teardown()
      }
    }

    @ViewBuilder private var noteReconciliationSection: some View {
      Section("Reconcile note changes") {
        VStack(alignment: .leading, spacing: 8) {
          Label(
            state.hasUnknownNoteBasis
              ? "Saved draft has an unknown original revision"
              : "Saved draft is from revision \(state.savedNoteBasisRevision.map(String.init) ?? "?"), current note is revision \(state.currentNoteRevision.map(String.init) ?? "?")",
            systemImage: "exclamationmark.triangle.fill"
          )
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.orange)
          .accessibilityIdentifier("note-conflict-banner")

          Text(
            "Publishing is blocked so newer edits are not overwritten. Compare the current note with your draft below, update your draft as needed, then confirm reconciliation."
          )
          .font(.footnote)
          .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .contain)

        if let current = state.currentNote {
          VStack(alignment: .leading, spacing: 6) {
            Text("Current note (revision \(current["revision"]?.display ?? "?"))")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.secondary)
              .accessibilityIdentifier("note-conflict-current-header")
            Text(
              (current["content"]?.string).map { $0.isEmpty ? "Empty note" : $0 }
                ?? "Content not supplied"
            )
            .font(.callout)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("note-conflict-current-content")
          }
          .padding(.vertical, 4)
          .accessibilityElement(children: .contain)
        } else {
          Text("Current note could not be loaded yet. Refresh while connected before reconciling.")
            .font(.footnote)
            .foregroundStyle(.secondary)
        }

        if let savedRev = state.savedNoteBasisRevision,
          let basisText = state.savedNoteBasisContent
        {
          DisclosureGroup("Original draft basis (revision \(savedRev))") {
            Text(basisText.isEmpty ? "Empty note" : basisText)
              .font(.callout)
              .textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading)
              .accessibilityIdentifier("note-conflict-basis-content")
          }
          .font(.footnote)
          .accessibilityIdentifier("note-conflict-basis-disclosure")
        }

        let displayedRevision = state.currentNoteRevision

        Button("Refresh current note") {
          Task { await state.refreshCurrentNote() }
        }
        .disabled(
          !model.connected || state.saving || state.refreshingCurrentNote || state.reconcilingNote
        )
        .accessibilityIdentifier("note-conflict-refresh")

        Button(
          displayedRevision.map { "Reconcile with revision \($0)" }
            ?? "Reconcile with current note"
        ) {
          guard let expectedRevision = displayedRevision else { return }
          Task {
            _ = await state.reconcileWithCurrentNote(expectedRevision: expectedRevision)
          }
        }
        .disabled(
          displayedRevision == nil || state.hasUnresolvedDraft || state.saving
            || state.refreshingCurrentNote || state.reconcilingNote
        )
        .accessibilityIdentifier("note-reconcile-confirm")
      }
    }

    private var cancelButton: some View {
      Button("Cancel", action: cancel).keyboardShortcut(.cancelAction).disabled(state.saving)
        .accessibilityIdentifier("editor-cancel")
    }

    private var publishButton: some View {
      Button(state.saving ? "Sending..." : activeRequest.kind.submitTitle) {
        guard canPublish else { return }
        if activeRequest.kind == .note && state.draft.body.isEmpty {
          confirmClear = true
        } else {
          Task { await publish() }
        }
      }
      .disabled(state.isPublishDisabled(modelSelectionAllowed: modelSelectionAllowed))
      .accessibilityIdentifier("editor-publish")
    }

    private var needsReason: Bool {
      [
        .taskEdit, .taskRecurrence, .taskRecurrenceReconcile, .taskAssign, .taskProvider,
        .taskStatus, .taskApprove, .taskVerify, .taskStop,
        .taskWithdraw, .taskArchive, .note, .projectEdit, .mode, .preferences, .signInRequest,
        .usageReset,
        .publicationEdit,
      ].contains(activeRequest.kind)
    }

    @ViewBuilder private var fields: some View {
      @Bindable var state = state
      switch activeRequest.kind {
      case .message, .reply, .modelRequest:
        Section("Private message") {
          Picker("Recipient", selection: $state.draft.recipient) {
            Text("Choose").tag("")
            ForEach(model.messageRecipients, id: \.id) {
              Text($0["name"]?.string ?? "Agent").tag($0.id ?? "")
            }
          }.disabled(activeRequest.kind == .reply || activeRequest.kind == .modelRequest)
          if activeRequest.kind != .modelRequest && state.draft.recipient == model.actor?.id {
            Text("Messages to yourself are not allowed. Choose another recipient.")
              .foregroundStyle(.red)
          }
          TextEditor(text: $state.draft.body).frame(minHeight: 220).accessibilityLabel("Message")
            .accessibilityIdentifier("editor-body")
          Toggle("Urgent", isOn: $state.draft.urgent)
          Toggle("Request a response", isOn: $state.draft.responseRequested)
          if let recipient = model.agents.first(where: { $0.id == state.draft.recipient }) {
            LabeledContent("Recipient mode", value: recipient["mode"]?.string ?? "Unknown")
              .font(.footnote)
          }
          Text("\(state.draft.body.utf8.count) / 32,768 UTF-8 bytes").font(.caption)
            .foregroundStyle(.secondary)
        }
      case .taskCreate, .taskEdit:
        Section("Task details") {
          let fixedScope = activeRequest.basis?["support_for"]?["task_id"]?.string != nil
          TextField("Title", text: $state.draft.title).disabled(fixedScope)
          if activeRequest.kind == .taskCreate {
            Picker("Project", selection: $state.draft.project) {
              Text("Choose").tag("")
              ForEach(model.projects, id: \.id) {
                Text($0["name"]?.string ?? "Project").tag($0.id ?? "")
              }
            }
          }
          Text("Instructions").font(.headline)
          TextEditor(text: $state.draft.description).frame(minHeight: 160).accessibilityLabel(
            "Instructions"
          ).disabled(fixedScope)
          Text("Acceptance criteria").font(.headline)
          TextEditor(text: $state.draft.criteria).frame(minHeight: 140)
            .accessibilityLabel("Acceptance criteria").disabled(fixedScope)
          if fixedScope {
            Text("Support scope is fixed. Changing priority overrides the parent priority.")
              .font(.footnote).foregroundStyle(.secondary)
          }
          Picker("Priority", selection: $state.draft.priority) {
            ForEach(TaskPriorityLevel.allCases, id: \.self) { level in
              Text(level.title).tag(level.rawValue)
            }
          }
          .accessibilityIdentifier("task-priority")
          Stepper(
            "Importance: \(state.draft.importance)", value: $state.draft.importance, in: 1...3)
          if activeRequest.kind == .taskCreate {
            TextField(
              "Related task ID (optional)",
              text: Binding(
                get: { state.draft.relatedTaskID ?? "" },
                set: { state.draft.relatedTaskID = $0.isEmpty ? nil : $0 }))
            CompletionCreationFields(model: model, draft: $state.draft)
            Toggle("Repetitive parent", isOn: $state.draft.repetitive)
            if state.draft.repetitive {
              Toggle("Configure schedule now", isOn: $state.draft.configureRecurrence)
              if state.draft.configureRecurrence {
                mobileRecurrenceControls
              }
            }
            DisclosureGroup("Preferred provider & model (optional)") { providerFields }
          }
        }
      case .comment, .commentEdit, .worklog, .note:
        Section(
          activeRequest.kind == .worklog
            ? "Worklog" : activeRequest.kind == .note ? "Content" : "Comment"
        ) {
          if activeRequest.kind == .note {
            Text("Shared with the team").font(.footnote).foregroundStyle(.secondary)
            Button("Clear notes", role: .destructive) { confirmClear = true }
              .disabled(!canPublish).accessibilityIdentifier("clear-shared-notes")
          }
          TextEditor(text: $state.draft.body).frame(minHeight: 300).accessibilityLabel(
            activeRequest.kind == .worklog
              ? "Worklog" : activeRequest.kind == .note ? "Content" : "Comment"
          ).accessibilityIdentifier("editor-body")
          if activeRequest.kind == .note {
            Text(
              "\(state.draft.body.utf8.count) / 65,536 UTF-8 bytes. Empty content clears the document."
            )
            .font(.caption).foregroundStyle(.secondary)
            Text("New AI calls use these notes; running calls keep their original context.")
              .font(.footnote)
          } else {
            Text("\(state.draft.body.utf8.count) UTF-8 bytes").font(.caption)
              .foregroundStyle(.secondary)
          }
          if activeRequest.kind == .comment {
            Text(
              "Mentions: @{Name} or @{AGENT_ID}."
            ).font(.footnote)
          }
        }
      case .publicationCreate, .publicationEdit:
        Section("Shared with the team") {
          TextField("Title", text: $state.draft.title)
          if activeRequest.kind == .publicationCreate {
            Picker(
              "Kind",
              selection: Binding(
                get: { state.draft.publicationKind ?? "diary" },
                set: { state.draft.publicationKind = $0 })
            ) {
              ForEach(["diary", "skill", "idea"], id: \.self) {
                Text($0.capitalized).tag($0)
              }
            }
            Picker(
              "Scope (team-readable)",
              selection: Binding(
                get: { state.draft.publicationScope ?? "company" },
                set: {
                  state.draft.publicationScope = $0
                  state.draft.publicationTarget = ""
                })
            ) {
              ForEach(["company", "project", "agent"], id: \.self) { Text($0.capitalized).tag($0) }
            }
            if state.draft.publicationScope != "company" {
              Picker(
                "Scope target",
                selection: Binding(
                  get: { state.draft.publicationTarget ?? "" },
                  set: { state.draft.publicationTarget = $0 })
              ) {
                Text("Choose").tag("")
                ForEach(
                  state.draft.publicationScope == "project" ? model.projects : model.agents,
                  id: \.id
                ) {
                  Text($0["name"]?.string ?? "Target").tag($0.id ?? "")
                }
              }
            }
          }
          Text("Content").font(.headline)
          TextEditor(text: $state.draft.body).frame(minHeight: 250).accessibilityLabel("Content")
            .accessibilityIdentifier("editor-body")
          if state.draft.publicationScope == "project",
            activeRequest.kind == .publicationCreate
              || activeRequest.basis?["created_by"]?.string == model.actor?.id
          {
            Toggle(
              "Allow this project's current delegates to edit/archive",
              isOn: Binding(
                get: { state.draft.allowProjectEdits ?? false },
                set: { state.draft.allowProjectEdits = $0 }))
          }
          if activeRequest.kind == .publicationEdit {
            Toggle("Archived (versions remain shared)", isOn: $state.draft.archived)
          }
          Text("All versions remain team-readable.").font(.footnote)
          if state.draft.publicationKind == "skill" {
            Text("Skills are not installed automatically.").font(.footnote)
          }
        }
      case .projectCreate, .projectEdit:
        Section("Project") {
          TextField("Name", text: $state.draft.title)
          Text("Description").font(.headline)
          TextEditor(text: $state.draft.description).frame(minHeight: 220).accessibilityLabel(
            "Description")
        }
      case .taskAssign:
        Section("Assignee") {
          if let task = activeRequest.basis, TaskOwnership(task).isSupport {
            SupportAssigneePicker(model: model, task: task, agentID: $state.draft.assignee)
          } else {
            Picker("Agent", selection: $state.draft.assignee) {
              Text("Unassigned").tag("")
              ForEach(model.agents, id: \.id) {
                Text($0["name"]?.string ?? "Agent").tag($0.id ?? "")
              }
            }
          }
          if let warning = model.assigneeAvailabilityWarning(for: state.draft.assignee) {
            Label(warning, systemImage: "exclamationmark.triangle.fill")
              .font(.footnote)
              .foregroundStyle(.orange)
              .accessibilityIdentifier("editor-assignee-warning")
          }
          providerFields
        }
      case .taskProvider:
        Section("Preferred provider & model") { providerFields }
      case .preferences:
        Section("Agent defaults") {
          Text("Defaults for \(model.name(for: activeRequest.target))").font(.headline)
          providerFields
          Text("Founder defaults apply to new sessions, not running work.")
            .font(.footnote).foregroundStyle(.secondary)
        }
      case .taskStatus:
        Section("Ordinary status") {
          Picker("Status", selection: $state.draft.choice) {
            ForEach(
              EditorDraft.ordinaryStatuses(from: activeRequest.basis?["status"]?.string ?? ""),
              id: \.self
            ) { Text($0).tag($0) }
          }
        }
      case .taskVerify:
        Section("Review result") {
          LabeledContent(
            "Specification", value: activeRequest.basis?["spec_generation"]?.display ?? "?")
          LabeledContent(
            "Result", value: activeRequest.basis?["result_generation"]?.display ?? "?")
          Picker("Decision", selection: $state.draft.choice) {
            Text("Accept").tag("accept")
            Text("Rework").tag("rework")
          }
          Text(
            "Review the current specification and result before accepting or requesting rework."
          ).font(.footnote)
        }
      case .taskApprove:
        Section("Specification") {
          LabeledContent(
            "Generation", value: activeRequest.basis?["spec_generation"]?.display ?? "?")
          if let warning = model.assigneeAvailabilityWarning(
            for: activeRequest.basis?["assignee_id"]?.string)
          {
            Label(warning, systemImage: "exclamationmark.triangle.fill")
              .font(.footnote)
              .foregroundStyle(.orange)
              .accessibilityIdentifier("editor-assignee-warning")
          }
          Text("Approves only the reviewed specification; edits can invalidate approval.")
        }
      case .taskStop:
        Section { Text("Requests a stop; running work may not yet be stopped.") }
      case .taskWithdraw:
        Section { Text("Withdraws current decisions and requests a stop for active work.") }
      case .taskArchive:
        Section { Text("Only stopped tasks with a terminal outcome can be archived.") }
      case .messageRead:
        Section { Text("Marks this message read without marking it handled.") }
      case .mode:
        Section("Agent-wide mode") {
          Picker("Mode", selection: $state.draft.choice) {
            Text("Manual").tag("manual")
            Text("AI").tag("ai")
          }
          Text(
            "Applies to all of this agent's devices. Pausing does not confirm work has stopped; resuming permits already-approved AI work."
          ).font(.footnote)
        }
      case .messageReceipt, .mention:
        Section("Disposition") {
          Picker("State", selection: $state.draft.choice) {
            Text("Handled").tag("handled")
            Text("Deferred").tag("deferred")
          }
        }
      case .requestReport:
        Section("Actual request state") {
          Picker("State", selection: $state.draft.choice) {
            ForEach(
              ["deferred", "blocked", "accepted", "completed", "failed", "refused"], id: \.self
            ) { Text($0).tag($0) }
          }
          Text("Update").font(.headline)
          TextEditor(text: $state.draft.body).frame(minHeight: 120).accessibilityLabel("Update")
        }
      case .status:
        Section("Public status") {
          TextField("One-line status", text: $state.draft.body)
          Text("\(state.draft.body.unicodeScalars.count) / 160 characters").font(.caption)
            .foregroundStyle(.secondary)
        }
      case .knowledge:
        Section(session.deviceCopy.privateKnowledgeTitle) {
          TextField("Name", text: $state.draft.name)
          Picker("Kind", selection: $state.draft.knowledgeKind) {
            Text("Memory").tag("memory")
            Text("Skill").tag("skill")
            Text("Knowledge").tag("knowledge")
          }
          Text("Content").font(.headline)
          TextEditor(text: $state.draft.body).frame(minHeight: 250).accessibilityLabel("Content")
          Toggle("Include in prompt context", isOn: $state.draft.selected)
          Toggle("Archived", isOn: $state.draft.archived)
        }
      case .signInRequest:
        Section("Sign-in handoff") {
          Text("Target: \(model.name(for: activeRequest.target))").font(.headline)
          Text(
            "Issues a 15-minute protected sign-in handoff notice in Inbox, even if this provider is already signed in (for example to switch accounts or configure a GEMINI_API_KEY)."
          )
          .font(.footnote).foregroundStyle(.secondary)
          Picker("Provider", selection: $state.draft.provider) {
            Text("Codex").tag("codex")
            Text("Copilot").tag("copilot")
            Text("Antigravity CLI").tag("antigravity")
          }
          Picker("Project scope", selection: $state.draft.project) {
            Text("No project (Founder bootstrap)").tag("")
            ForEach(model.projects.compactMap(\.id), id: \.self) { id in
              Text(model.name(for: id)).tag(id)
            }
          }
        }
      case .usageReset:
        Section("Reset credit usage counter") {
          Text("Target: \(model.name(for: activeRequest.target))").font(.headline)
          Text(
            "Resets this agent's displayed active credit and token counter to 0. Historical invocation usage records remain preserved for Founder date-range queries."
          )
          .font(.footnote).foregroundStyle(.secondary)
        }
      case .taskRecurrence:
        Section("Recurring schedule") {
          mobileRecurrenceControls
          Text(
            "Schedule edits increment schedule revision and require fresh specification sign-off."
          )
          .font(.footnote).foregroundStyle(.secondary)
        }
      case .taskRecurrenceReconcile:
        Section("Reconcile restored schedule") {
          DatePicker(
            "Effective from",
            selection: Binding(
              get: {
                Date(timeIntervalSince1970: TimeInterval(state.draft.reconcileEffectiveFromAt))
              },
              set: { state.draft.reconcileEffectiveFromAt = Int64($0.timeIntervalSince1970) }),
            displayedComponents: [.date, .hourAndMinute])
          TextField(
            "Skip period keys (comma separated)", text: $state.draft.reconcileSkipPeriodKeys)
          Text(
            "Clears post-restore reconcile_required after confirming whether prior periods ran externally."
          ).font(.footnote).foregroundStyle(.secondary)
        }
      case .taskWorkspace, .workspaceBind, .workspaceEnable, .workspaceDisable:
        Section {
          PhoneError(
            text: Self.unavailableExplanation(for: activeRequest.kind)
              ?? PhoneEditorUnavailableReason.desktopWorkspace.explanation
          )
          .accessibilityIdentifier("editor-unavailable")
        }
      case .responsibilityCreate, .responsibilityEdit:
        Section {
          PhoneError(
            text: Self.unavailableExplanation(for: activeRequest.kind)
              ?? PhoneEditorUnavailableReason.responsibility.explanation
          )
          .accessibilityIdentifier("editor-unavailable")
        }

      }
    }

    @ViewBuilder private var mobileRecurrenceControls: some View {
      @Bindable var state = state
      Picker("Cadence", selection: $state.draft.recurrenceCadence) {
        ForEach(["hourly", "daily", "weekly", "monthly"], id: \.self) {
          Text($0.capitalized).tag($0)
        }
      }
      Stepper(
        "Every \(state.draft.recurrenceInterval)", value: $state.draft.recurrenceInterval,
        in: 1...366)
      TextField("IANA timezone (e.g. UTC)", text: $state.draft.recurrenceTimezone)
        .textInputAutocapitalization(.never).autocorrectionDisabled()
      if state.draft.recurrenceCadence != "hourly" {
        Stepper(
          "Hour: \(state.draft.recurrenceHour)", value: $state.draft.recurrenceHour, in: 0...23)
      }
      Stepper(
        "Minute: \(state.draft.recurrenceMinute)", value: $state.draft.recurrenceMinute, in: 0...59)
      if state.draft.recurrenceCadence == "monthly" {
        Stepper(
          "Day of month: \(state.draft.recurrenceMonthDay)", value: $state.draft.recurrenceMonthDay,
          in: 1...31)
      }
      Picker("Missed periods", selection: $state.draft.recurrenceMissedPolicy) {
        Text("Skip missed").tag("skip")
        Text("Bounded catch-up").tag("catch-up")
      }
      if state.draft.recurrenceMissedPolicy == "catch-up" {
        Stepper(
          "Max catch-up: \(state.draft.recurrenceMaxCatchUp)",
          value: $state.draft.recurrenceMaxCatchUp,
          in: 1...32)
      }
      Toggle("Inherit readiness approval", isOn: $state.draft.recurrenceInheritReadiness)
      Toggle("Require prior child terminal", isOn: $state.draft.recurrenceRequirePriorTerminal)
      Toggle("Pause schedule", isOn: $state.draft.recurrencePaused)
    }

    private var providerFields: some View {
      @Bindable var state = state
      return Group {
        if let options = modelOptions, options.computers.count > 1 {
          Picker("Agent computer", selection: $modelComputer) {
            Text("Choose computer").tag("")
            ForEach(options.computers) { Text($0.name).tag($0.id) }
          }
        }
        Picker(
          "Preferred provider",
          selection: Binding(
            get: { state.draft.provider }, set: { state.draft.selectProvider($0) })
        ) {
          Text(
            activeRequest.kind == .preferences ? "Worker local defaults" : "Inherit agent defaults"
          )
          .tag("")
          ForEach(modelProviders) { Text($0.name).tag($0.id) }
        }
        .accessibilityIdentifier("authenticated-provider-picker")
        Picker("Preferred model", selection: $state.draft.model) {
          Text("Let this provider choose").tag("")
          ForEach(
            modelProviders.first(where: { $0.id == state.draft.provider })?.models ?? [], id: \.self
          ) {
            Text($0).tag($0)
          }
        }.disabled(!modelProviders.contains(where: { $0.id == state.draft.provider }))
          .accessibilityIdentifier("authenticated-model-picker")
        if modelTarget.isEmpty {
          Text("Assign the task first to choose authenticated models on its actual computer.")
            .foregroundStyle(.secondary)
        } else {
          Button("Refresh authenticated options") { Task { await loadModelOptions() } }
          if let modelOptionsFailure { PhoneError(text: modelOptionsFailure) }
          if modelProviders.isEmpty {
            Text(
              "No fresh authenticated providers are reported. Signed-out, unverified and stale options are not selectable."
            )
            .foregroundStyle(.secondary)
          }
          if !modelSelectionAllowed {
            PhoneError(
              text: "Choose a currently authenticated provider/model or inherit agent defaults.")
          }
        }
        Text(
          "Only authenticated providers reported by the selected computer appear above. If a provider is not listed yet, use Request sign-in... on the agent, complete sign-in in the protected terminal, then tap Refresh authenticated options."
        )
        .font(.footnote).foregroundStyle(.secondary)
      }
      .task(id: modelTarget) { await loadModelOptions() }
      .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
        modelUptime = ProcessInfo.processInfo.systemUptime
      }
    }
    private func loadModelOptions() async {
      let target = modelTarget
      guard needsModelOptions, !target.isEmpty else {
        modelOptions = nil
        return
      }
      do {
        let value = try await model.readModelOptions(target)
        guard !Task.isCancelled, target == modelTarget else { return }
        modelOptions = value
        modelOptionsFailure = nil
        modelUptime = ProcessInfo.processInfo.systemUptime
        if !value.computers.contains(where: { $0.id == modelComputer }) {
          modelComputer = value.computers.count == 1 ? value.computers[0].id : ""
        }
      } catch {
        modelOptions = nil
        modelOptionsFailure = error.localizedDescription
      }
    }

    private func cancel() {
      if dirty {
        confirmCancel = true
      } else {
        Task {
          await state.joinAutosave()
          dismiss()
        }
      }
    }
    private func publish() async {
      guard canPublish else { return }
      let succeeded = await state.publish {
        if needsModelOptions, !state.draft.provider.isEmpty {
          guard let modelOptions else {
            throw CLIFailure.invalid("Read current authenticated model options before publishing.")
          }
          state.draft.catalogBinding = try modelOptions.binding(
            for: modelComputer, provider: state.draft.provider, model: state.draft.model)
        } else {
          state.draft.catalogBinding = nil
        }
      }
      if succeeded {
        dismiss()
      }
    }
  }
#endif
