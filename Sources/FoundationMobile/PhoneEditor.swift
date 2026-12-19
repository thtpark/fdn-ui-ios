#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI
  import UIKit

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
    @State private var confirmClear = false
    @State private var failure: String?
    @State private var autosave: Task<Void, Never>?
    @State private var modelOptions: AuthenticatedModelOptions?
    @State private var modelComputer = ""
    @State private var modelOptionsFailure: String?
    @State private var modelUptime = ProcessInfo.processInfo.systemUptime
    @ScaledMetric(relativeTo: .subheadline) private var weekdayMinWidth: CGFloat = 72
    private var model: AppModel { session.model }
    private var dirty: Bool { draft != original || restored }
    private var recurrenceWeekdayError: String? {
      draft.recurrenceWeekdayValidationMessage(for: request.kind)
    }
    private var canPublish: Bool {
      guard ![.message, .reply].contains(request.kind) || draft.recipient != model.actor?.id else {
        return false
      }
      guard modelSelectionAllowed else { return false }
      return session.manualAvailable
        || (session.foreground && request.kind == .messageRead && model.messageReadAvailable)
        || (session.foreground && [.signInRequest, .usageReset].contains(request.kind)
          && model.founderAgentControlsAvailable)
        || (session.foreground && model.connected && model.actor?.founder == true
          && request.kind == .mode && draft.choice == "manual")
    }
    private var needsModelOptions: Bool {
      [.preferences, .taskAssign, .taskProvider, .taskCreate].contains(request.kind)
    }
    private var modelTarget: String {
      switch request.kind {
      case .preferences: request.target.isEmpty ? model.actor?.id ?? "" : request.target
      case .taskAssign: draft.assignee
      case .taskProvider: request.basis?["assignee_id"]?.string ?? ""
      default: ""
      }
    }
    private var modelProviders: [AuthenticatedModelProvider] {
      modelOptions?.providers(on: modelComputer, uptime: modelUptime) ?? []
    }
    private var modelSelectionAllowed: Bool {
      guard needsModelOptions, !draft.provider.isEmpty else { return true }
      guard let modelOptions, modelOptions.agentID == modelTarget else { return false }
      return
        (try? modelOptions.binding(
          for: modelComputer, provider: draft.provider, model: draft.model, uptime: modelUptime))
        != nil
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
          if let revision = request.reviewedRevision {
            Section {
              Text("Based on revision \(revision)").font(.footnote)
            }
          }
          fields
          if [
            .message, .reply, .taskCreate, .taskEdit, .comment, .commentEdit, .worklog,
            .publicationCreate, .publicationEdit,
          ].contains(request.kind) {
            Section {
              AttachmentPicker(
                model: model, teamOnly: ![.message, .reply].contains(request.kind),
                selection: Binding(
                  get: { draft.attachmentIDs ?? [] }, set: { draft.attachmentIDs = $0 }),
                markdown: [.taskCreate, .taskEdit].contains(request.kind)
                  ? $draft.description : $draft.body)
            }
          }
          if needsReason {
            Section("Change reason") {
              TextEditor(text: $draft.reason).frame(minHeight: 90).accessibilityLabel(
                "Change reason"
              ).accessibilityIdentifier("editor-change-reason")
            }
          }
          if request.kind == .taskEdit {
            Section {
              Text(
                "Specification edits invalidate prior approval; priority and importance updates preserve readiness."
              ).font(.footnote).foregroundStyle(.secondary)
            }
          }
        }.disabled(!loaded || saving)
          .navigationTitle(request.kind.title).navigationBarTitleDisplayMode(.inline)
          .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
              Button("Cancel", action: cancel).disabled(saving)
                .accessibilityIdentifier("editor-keyboard-cancel")
              Spacer()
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
      .interactiveDismissDisabled(dirty || saving || !loaded)
      .alert("Unpublished changes", isPresented: $confirmCancel) {
        Button("Discard changes", role: .destructive) { Task { await discard() } }
        Button("Keep draft and close") { Task { await keepAndClose() } }
        Button("Keep editing", role: .cancel) { confirmCancel = false }
      } message: {
        Text("Discard removes only the text draft, never an unresolved dispatched proposal.")
      }
      .alert("Clear shared notes?", isPresented: $confirmClear) {
        Button("Clear notes", role: .destructive) {
          draft.body = ""
          Task { await publish() }
        }
        Button("Keep editing", role: .cancel) { confirmClear = false }
          .accessibilityIdentifier("clear-notes-cancel")
      } message: {
        Text("Publishes an empty document at the reviewed revision.")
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
        .accessibilityIdentifier("editor-cancel")
    }

    private var publishButton: some View {
      Button(saving ? "Sending..." : request.kind.submitTitle) {
        resignKeyboard()
        if request.kind == .note && draft.body.isEmpty {
          confirmClear = true
        } else {
          Task { await publish() }
        }
      }
      .disabled(!loaded || saving || !canPublish || recurrenceWeekdayError != nil)
      .accessibilityIdentifier("editor-publish")
    }

    private var needsReason: Bool {
      [
        .taskEdit, .taskRecurrence, .taskRecurrenceReconcile, .taskAssign, .taskProvider,
        .taskStatus, .taskApprove, .taskVerify, .taskStop,
        .taskWithdraw, .taskArchive, .note, .projectEdit, .mode, .preferences, .signInRequest,
        .usageReset,
        .publicationEdit,
      ].contains(request.kind)
    }

    @ViewBuilder private var fields: some View {
      switch request.kind {
      case .message, .reply, .modelRequest:
        Section("Private message") {
          Picker("Recipient", selection: $draft.recipient) {
            Text("Choose").tag("")
            ForEach(model.messageRecipients, id: \.id) {
              Text($0["name"]?.string ?? "Agent").tag($0.id ?? "")
            }
          }.disabled(request.kind == .reply || request.kind == .modelRequest)
          if request.kind != .modelRequest && draft.recipient == model.actor?.id {
            Text("Messages to yourself are not allowed. Choose another recipient.")
              .foregroundStyle(.red)
          }
          TextEditor(text: $draft.body).frame(minHeight: 220).accessibilityLabel("Message")
            .accessibilityIdentifier("editor-body")
          Toggle("Urgent", isOn: $draft.urgent)
          Toggle("Request a response", isOn: $draft.responseRequested)
          if let recipient = model.agents.first(where: { $0.id == draft.recipient }) {
            LabeledContent("Recipient mode", value: recipient["mode"]?.string ?? "Unknown")
              .font(.footnote)
          }
          Text("\(draft.body.utf8.count) / 32,768 UTF-8 bytes").font(.caption)
            .foregroundStyle(.secondary)
        }
      case .taskCreate, .taskEdit:
        Section("Task details") {
          TextField("Title", text: $draft.title)
            .accessibilityIdentifier("editor-task-title")
          if request.kind == .taskCreate {
            Picker("Project", selection: $draft.project) {
              Text("Choose").tag("")
              ForEach(model.projects, id: \.id) {
                Text($0["name"]?.string ?? "Project").tag($0.id ?? "")
              }
            }
            .accessibilityIdentifier("editor-task-project")
          }
          Text("Instructions").font(.headline)
          TextEditor(text: $draft.description).frame(minHeight: 160).accessibilityLabel(
            "Instructions"
          ).accessibilityIdentifier("editor-task-instructions")
          Text("Acceptance criteria").font(.headline)
          TextEditor(text: $draft.criteria).frame(minHeight: 140)
            .accessibilityLabel("Acceptance criteria")
            .accessibilityIdentifier("editor-task-criteria")
          Stepper("Priority: \(draft.priority)", value: $draft.priority, in: 1...4)
          Stepper("Importance: \(draft.importance)", value: $draft.importance, in: 1...3)
          if request.kind == .taskCreate {
            TextField(
              "Related task ID (optional)",
              text: Binding(
                get: { draft.relatedTaskID ?? "" },
                set: { draft.relatedTaskID = $0.isEmpty ? nil : $0 }))
            Toggle("Repetitive parent", isOn: $draft.repetitive)
              .accessibilityIdentifier("editor-repetitive-toggle")
            if draft.repetitive {
              Toggle("Configure schedule now", isOn: $draft.configureRecurrence)
                .accessibilityIdentifier("editor-configure-recurrence-toggle")
              if draft.configureRecurrence {
                mobileRecurrenceControls
              }
            }
            DisclosureGroup("Preferred provider & model (optional)") { providerFields }
          }
        }
      case .comment, .commentEdit, .worklog, .note:
        Section(
          request.kind == .worklog ? "Worklog" : request.kind == .note ? "Content" : "Comment"
        ) {
          if request.kind == .note {
            Text("Shared with the team").font(.footnote).foregroundStyle(.secondary)
            Button("Clear notes", role: .destructive) { confirmClear = true }
              .disabled(!canPublish).accessibilityIdentifier("clear-shared-notes")
          }
          TextEditor(text: $draft.body).frame(minHeight: 300).accessibilityLabel(
            request.kind == .worklog ? "Worklog" : request.kind == .note ? "Content" : "Comment"
          ).accessibilityIdentifier("editor-body")
          if request.kind == .note {
            Text(
              "\(draft.body.utf8.count) / 65,536 UTF-8 bytes. Empty content clears the document."
            )
            .font(.caption).foregroundStyle(.secondary)
            Text("New AI calls use these notes; running calls keep their original context.")
              .font(.footnote)
          } else {
            Text("\(draft.body.utf8.count) UTF-8 bytes").font(.caption).foregroundStyle(.secondary)
          }
          if request.kind == .comment {
            Text(
              "Mentions: @{Name} or @{AGENT_ID}."
            ).font(.footnote)
          }
        }
      case .publicationCreate, .publicationEdit:
        Section("Shared with the team") {
          TextField("Title", text: $draft.title)
          if request.kind == .publicationCreate {
            Picker(
              "Kind",
              selection: Binding(
                get: { draft.publicationKind ?? "diary" }, set: { draft.publicationKind = $0 })
            ) {
              ForEach(["diary", "skill", "idea"], id: \.self) {
                Text($0.capitalized).tag($0)
              }
            }
            Picker(
              "Scope (team-readable)",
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
          Text("Content").font(.headline)
          TextEditor(text: $draft.body).frame(minHeight: 250).accessibilityLabel("Content")
            .accessibilityIdentifier("editor-body")
          if draft.publicationScope == "project",
            request.kind == .publicationCreate
              || request.basis?["created_by"]?.string == model.actor?.id
          {
            Toggle(
              "Allow this project's current delegates to edit/archive",
              isOn: Binding(
                get: { draft.allowProjectEdits ?? false }, set: { draft.allowProjectEdits = $0 }))
          }
          if request.kind == .publicationEdit {
            Toggle("Archived (versions remain shared)", isOn: $draft.archived)
          }
          Text("All versions remain team-readable.").font(.footnote)
          if draft.publicationKind == "skill" {
            Text("Skills are not installed automatically.").font(.footnote)
          }
        }
      case .projectCreate, .projectEdit:
        Section("Project") {
          TextField("Name", text: $draft.title)
          Text("Description").font(.headline)
          TextEditor(text: $draft.description).frame(minHeight: 220).accessibilityLabel(
            "Description")
        }
      case .taskAssign:
        Section("Assignee") {
          Picker("Agent", selection: $draft.assignee) {
            Text("Unassigned").tag("")
            ForEach(model.agents, id: \.id) { Text($0["name"]?.string ?? "Agent").tag($0.id ?? "") }
          }
          if let warning = model.assigneeAvailabilityWarning(for: draft.assignee) {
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
          Text("Defaults for \(model.name(for: request.target))").font(.headline)
          providerFields
          Text("Founder defaults apply to new sessions, not running work.")
            .font(.footnote).foregroundStyle(.secondary)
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
        Section("Review result") {
          LabeledContent("Specification", value: request.basis?["spec_generation"]?.display ?? "?")
          LabeledContent("Result", value: request.basis?["result_generation"]?.display ?? "?")
          Picker("Decision", selection: $draft.choice) {
            Text("Accept").tag("accept")
            Text("Rework").tag("rework")
          }
          Text(
            "Review the current specification and result before accepting or requesting rework."
          ).font(.footnote)
        }
      case .taskApprove:
        Section("Specification") {
          LabeledContent("Generation", value: request.basis?["spec_generation"]?.display ?? "?")
          if let warning = model.assigneeAvailabilityWarning(
            for: request.basis?["assignee_id"]?.string)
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
          Picker("Mode", selection: $draft.choice) {
            Text("Manual").tag("manual")
            Text("AI").tag("ai")
          }
          Text(
            "Applies to all of this agent's devices. Pausing does not confirm work has stopped; resuming permits already-approved AI work."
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
          Text("Update").font(.headline)
          TextEditor(text: $draft.body).frame(minHeight: 120).accessibilityLabel("Update")
        }
      case .status:
        Section("Public status") {
          TextField("One-line status", text: $draft.body)
          Text("\(draft.body.unicodeScalars.count) / 160 characters").font(.caption)
            .foregroundStyle(.secondary)
        }
      case .knowledge:
        Section("Private to this iPhone") {
          TextField("Name", text: $draft.name)
          Picker("Kind", selection: $draft.knowledgeKind) {
            Text("Memory").tag("memory")
            Text("Skill").tag("skill")
            Text("Knowledge").tag("knowledge")
          }
          Text("Content").font(.headline)
          TextEditor(text: $draft.body).frame(minHeight: 250).accessibilityLabel("Content")
          Toggle("Include in prompt context", isOn: $draft.selected)
          Toggle("Archived", isOn: $draft.archived)
        }
      case .signInRequest:
        Section("Sign-in handoff") {
          Text("Target: \(model.name(for: request.target))").font(.headline)
          Text(
            "Issues a 15-minute protected sign-in handoff notice in Inbox, even if this provider is already signed in (for example to switch accounts or configure a GEMINI_API_KEY)."
          )
          .font(.footnote).foregroundStyle(.secondary)
          Picker("Provider", selection: $draft.provider) {
            Text("Codex").tag("codex")
            Text("Copilot").tag("copilot")
            Text("Antigravity CLI").tag("antigravity")
          }
          Picker("Project scope", selection: $draft.project) {
            Text("No project (Founder bootstrap)").tag("")
            ForEach(model.projects.compactMap(\.id), id: \.self) { id in
              Text(model.name(for: id)).tag(id)
            }
          }
        }
      case .usageReset:
        Section("Reset credit usage counter") {
          Text("Target: \(model.name(for: request.target))").font(.headline)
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
              get: { Date(timeIntervalSince1970: TimeInterval(draft.reconcileEffectiveFromAt)) },
              set: { draft.reconcileEffectiveFromAt = Int64($0.timeIntervalSince1970) }),
            displayedComponents: [.date, .hourAndMinute])
          TextField(
            "Skip period keys (comma separated)", text: $draft.reconcileSkipPeriodKeys)
          Text(
            "Clears post-restore reconcile_required after confirming whether prior periods ran externally."
          ).font(.footnote).foregroundStyle(.secondary)
        }
      case .taskWorkspace, .workspaceBind, .workspaceEnable, .workspaceDisable:
        Section {
          PhoneError(
            text: "Desktop workspace/provider controls are unavailable on this foreground phone.")
        }

      }
    }

    @ViewBuilder private var mobileRecurrenceControls: some View {
      Picker("Cadence", selection: $draft.recurrenceCadence) {
        ForEach(["hourly", "daily", "weekly", "monthly"], id: \.self) {
          Text($0.capitalized).tag($0)
        }
      }
      .accessibilityIdentifier("editor-recurrence-cadence")
      Stepper("Every \(draft.recurrenceInterval)", value: $draft.recurrenceInterval, in: 1...366)
      TextField("IANA timezone (e.g. UTC)", text: $draft.recurrenceTimezone)
        .textInputAutocapitalization(.never).autocorrectionDisabled()
      if draft.recurrenceCadence != "hourly" {
        Stepper("Hour: \(draft.recurrenceHour)", value: $draft.recurrenceHour, in: 0...23)
      }
      Stepper("Minute: \(draft.recurrenceMinute)", value: $draft.recurrenceMinute, in: 0...59)
      if draft.recurrenceCadence == "weekly" {
        weeklyWeekdayControls
      } else if draft.recurrenceCadence == "monthly" {
        Stepper(
          "Day of month: \(draft.recurrenceMonthDay)", value: $draft.recurrenceMonthDay, in: 1...31)
      }
      Picker("Missed periods", selection: $draft.recurrenceMissedPolicy) {
        Text("Skip missed").tag("skip")
        Text("Bounded catch-up").tag("catch-up")
      }
      if draft.recurrenceMissedPolicy == "catch-up" {
        Stepper(
          "Max catch-up: \(draft.recurrenceMaxCatchUp)", value: $draft.recurrenceMaxCatchUp,
          in: 1...32)
      }
      Toggle("Inherit readiness approval", isOn: $draft.recurrenceInheritReadiness)
      Toggle("Require prior child terminal", isOn: $draft.recurrenceRequirePriorTerminal)
      Toggle("Pause schedule", isOn: $draft.recurrencePaused)
    }

    @ViewBuilder private var weeklyWeekdayControls: some View {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text("Weekdays").font(.subheadline.weight(.medium))
          Spacer()
          Text(draft.recurrenceWeekdaySummary)
            .font(.caption)
            .foregroundStyle(recurrenceWeekdayError == nil ? Color.secondary : Color.red)
            .accessibilityIdentifier("editor-weekdays-summary")
        }
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: weekdayMinWidth), spacing: 8)],
          alignment: .leading,
          spacing: 8
        ) {
          ForEach(RecurrenceWeekday.all) { weekday in
            let selected = draft.isRecurrenceWeekdaySelected(weekday.id)
            Button {
              draft.toggleRecurrenceWeekday(weekday.id)
            } label: {
              HStack(spacing: 4) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                  .font(.caption)
                Text(weekday.shortLabel)
                  .font(.subheadline.weight(selected ? .semibold : .regular))
                  .lineLimit(1)
                  .minimumScaleFactor(0.85)
              }
              .padding(.horizontal, 8)
              .padding(.vertical, 8)
              .frame(maxWidth: .infinity, minHeight: 44)
              .foregroundStyle(selected ? Color.accentColor : Color.primary)
              .background(
                selected ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 10)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 10)
                  .strokeBorder(
                    selected ? Color.accentColor : Color.secondary.opacity(0.25),
                    lineWidth: selected ? 1.5 : 1)
              )
              .contentShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(weekday.fullName)
            .accessibilityInputLabels([weekday.fullName, weekday.shortLabel])
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("editor-weekday-\(weekday.id)")
          }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Weekdays")
        .accessibilityIdentifier("editor-weekdays-picker")
      }
      .padding(.vertical, 4)
      if let recurrenceWeekdayError {
        PhoneError(text: recurrenceWeekdayError)
          .accessibilityIdentifier("editor-weekdays-error")
      }
    }

    private var providerFields: some View {
      Group {
        if let options = modelOptions, options.computers.count > 1 {
          Picker("Agent computer", selection: $modelComputer) {
            Text("Choose computer").tag("")
            ForEach(options.computers) { Text($0.name).tag($0.id) }
          }
        }
        Picker(
          "Preferred provider",
          selection: Binding(get: { draft.provider }, set: { draft.selectProvider($0) })
        ) {
          Text(request.kind == .preferences ? "Worker local defaults" : "Inherit agent defaults")
            .tag("")
          ForEach(modelProviders) { Text($0.name).tag($0.id) }
        }
        .accessibilityIdentifier("authenticated-provider-picker")
        Picker("Preferred model", selection: $draft.model) {
          Text("Let this provider choose").tag("")
          ForEach(
            modelProviders.first(where: { $0.id == draft.provider })?.models ?? [], id: \.self
          ) {
            Text($0).tag($0)
          }
        }.disabled(!modelProviders.contains(where: { $0.id == draft.provider }))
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
        if request.kind == .signInRequest && model.connected && model.projects.isEmpty {
          await model.load(ReadQuery(.projects))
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
    private func resignKeyboard() {
      UIApplication.shared.sendAction(
        #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
    private func cancel() {
      resignKeyboard()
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
      if let recurrenceWeekdayError {
        failure = recurrenceWeekdayError
        return
      }
      saving = true
      defer { saving = false }
      await joinAutosave()
      do {
        if needsModelOptions, !draft.provider.isEmpty {
          guard let modelOptions else {
            throw CLIFailure.invalid("Read current authenticated model options before publishing.")
          }
          draft.catalogBinding = try modelOptions.binding(
            for: modelComputer, provider: draft.provider, model: draft.model)
        } else {
          draft.catalogBinding = nil
        }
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
