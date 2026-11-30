#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI

  struct PhoneChat: View {
    let session: MobileSession
    @State private var promptText = ""
    @State private var showingHistory = false
    @State private var showingProviderSettings = false
    @State private var showingSharedFilePicker = false
    @State private var pendingDeleteID: String?
    @FocusState private var composerFocused: Bool

    private var model: AppModel { session.model }

    private static let starterPrompts = [
      "Summarize unread Messages rooms and tasks awaiting verification.",
      "Inspect all agents and highlight any stale or offline diagnostics.",
      "List projects, delegates, and my assigned tasks.",
    ]

    private var activeProvider: ChatProviderOption? {
      model.chatProviders.first { $0.id == model.selectedChatProvider }
        ?? model.chatProviders.first(where: \.ready)
    }

    private var hasReadyProvider: Bool {
      model.chatProviders.isEmpty || model.chatProviders.contains(where: \.ready)
    }

    var body: some View {
      Group {
        if !model.connected {
          ScrollView {
            VStack(alignment: .leading, spacing: 20) {
              PhoneCard {
                Text("Connect as Founder to use AI Chat")
                  .font(.headline)
                Text(
                  "Chat reads live Foundation state, navigates screens, runs non-destructive commands automatically, and requests confirmation before destructive actions."
                )
                .font(.callout).foregroundStyle(.secondary)
                NavigationLink("Connection and identity", value: MobileDestination.connection)
                Button(session.busy ? "Connecting..." : "Connect") {
                  Task { await session.connect() }
                }
                .buttonStyle(.borderedProminent).disabled(session.busy)
              }
            }.padding(20)
          }.background(Color(.systemGroupedBackground))
        } else if model.actor?.founder != true {
          ScrollView {
            VStack(alignment: .leading, spacing: 20) {
              PhoneError(
                text:
                  "Direct AI chat is Founder-only. Worker computers operate unattended through their configured controller."
              )
            }.padding(20)
          }.background(Color(.systemGroupedBackground))
        } else {
          chatBody
        }
      }
      .navigationTitle(model.selectedChat?.title ?? "Chat")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        if model.connected && model.actor?.founder == true {
          ToolbarItem(placement: .topBarLeading) {
            Button {
              showingHistory = true
            } label: {
              Label("Chats", systemImage: "bubble.left.and.bubble.right")
            }
            .accessibilityIdentifier("phone-chat-history")
          }
          ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
              Task {
                _ = await model.createChat()
                composerFocused = true
              }
            } label: {
              Label("New chat", systemImage: "plus")
            }
            .disabled(model.chatBusy || !model.founderChatAvailable)
            .accessibilityIdentifier("phone-new-chat")

            Menu {
              Section("AI Provider") {
                ForEach(model.chatProviders) { option in
                  Button {
                    model.selectChatProvider(option.id)
                  } label: {
                    HStack {
                      Text(
                        option.ready
                          ? option.displayName
                          : "\(option.displayName) (\(option.statusLabel))")
                      if option.id == model.selectedChatProvider {
                        Image(systemName: "checkmark")
                      }
                    }
                  }
                }
              }
              if let models = activeProvider?.models, !models.isEmpty {
                Section("Model") {
                  Button {
                    model.selectChatModel("")
                  } label: {
                    HStack {
                      Text("Provider default")
                      if model.selectedChatModel.isEmpty { Image(systemName: "checkmark") }
                    }
                  }
                  ForEach(models, id: \.self) { item in
                    Button {
                      model.selectChatModel(item)
                    } label: {
                      HStack {
                        Text(item)
                        if model.selectedChatModel == item { Image(systemName: "checkmark") }
                      }
                    }
                  }
                }
              }
              if !session.preview {
                Button {
                  showingProviderSettings = true
                } label: {
                  Label("Provider settings...", systemImage: "key")
                }
              }
              Button {
                Task { await model.refreshChatProviders() }
              } label: {
                Label("Refresh providers", systemImage: "arrow.clockwise")
              }
            } label: {
              Label("Provider & model", systemImage: "sparkles")
            }
            .disabled(model.chatBusy)
            .accessibilityIdentifier("phone-chat-provider-menu")
          }
        }
      }
      .task(id: model.binding) {
        if model.connected && model.chatProviders.isEmpty {
          await model.refreshChatProviders()
        }
      }
      .sheet(isPresented: $showingHistory) {
        PhoneChatHistorySheet(
          session: session, pendingDeleteID: $pendingDeleteID, isPresented: $showingHistory)
      }
      .sheet(isPresented: $showingProviderSettings) {
        PhoneChatProviderSettingsSheet(session: session, isPresented: $showingProviderSettings)
      }
      .sheet(isPresented: $showingSharedFilePicker) {
        SharedFilePickerSheet(
          model: model,
          room: nil,
          allowMultiple: true,
          title: "Reference Shared Files",
          confirmTitle: "Insert"
        ) { picked in
          let tokens = picked.map(\.referenceToken).joined(separator: " ")
          if promptText.isEmpty || promptText.hasSuffix(" ") || promptText.hasSuffix("\n") {
            promptText += tokens + " "
          } else {
            promptText += " " + tokens + " "
          }
          composerFocused = true
        }
      }
      .onAppear {
        consumePendingDraftInsertion()
      }
      .onChange(of: model.pendingChatDraftInsertion) { _, _ in
        consumePendingDraftInsertion()
      }
      .confirmationDialog(
        "Delete this local chat?",
        isPresented: Binding(
          get: { pendingDeleteID != nil },
          set: { if !$0 { pendingDeleteID = nil } })
      ) {
        if let id = pendingDeleteID {
          Button("Delete chat", role: .destructive) {
            Task {
              await model.deleteChat(id)
              pendingDeleteID = nil
            }
          }
        }
        Button("Cancel", role: .cancel) { pendingDeleteID = nil }
      } message: {
        Text("Removes this local conversation from this iPhone.")
      }
    }

    private var chatBody: some View {
      VStack(spacing: 0) {
        statusHeader
        if let error = model.chatError {
          HStack(alignment: .top, spacing: 8) {
            PhoneError(text: error)
            Spacer()
            Button("Dismiss", systemImage: "xmark") { model.chatError = nil }
              .labelStyle(.iconOnly).buttonStyle(.plain)
              .frame(minWidth: 44, minHeight: 44)
          }.padding(.horizontal, 16)
        }
        if !model.chatLoadingProviders && !model.chatProviders.isEmpty
          && !model.chatProviders.contains(where: \.ready)
        {
          PhoneCard {
            Label("Configure an AI provider on this iPhone", systemImage: "key.fill")
              .font(.headline)
            Text(
              "Add a Google Gemini (Antigravity GEMINI_API_KEY), OpenAI, Anthropic, or HTTPS-compatible API key stored privately in this iPhone's Keychain."
            )
            .font(.callout).foregroundStyle(.secondary)
            Button("Provider settings...") {
              showingProviderSettings = true
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("phone-chat-configure-provider")
          }.padding(16)
        } else if !model.chatLoadingProviders,
          let selected = activeProvider, !selected.ready
        {
          PhoneCard {
            Label("\(selected.displayName) needs an API key", systemImage: "key.fill")
              .font(.headline)
            Text(
              "Configure your \(selected.id == "gemini" ? "GEMINI_API_KEY (same key used by Antigravity CLI)" : "\(selected.displayName) API key") in Keychain, or switch to another configured provider."
            )
            .font(.callout).foregroundStyle(.secondary)
            Button("Configure \(selected.displayName)...") {
              showingProviderSettings = true
            }
            .buttonStyle(.borderedProminent)
          }.padding(16)
        }

        timeline
        if let pending = model.pendingChatConfirmation {
          Divider()
          confirmationBanner(pending)
        }
        Divider()
        composer
      }
      .background(Color(.systemGroupedBackground))
    }

    private var statusHeader: some View {
      HStack(spacing: 10) {
        let providerLabel = activeProvider?.displayName ?? model.selectedChatProvider
        let modelLabel = model.selectedChatModel.isEmpty ? "" : " · \(model.selectedChatModel)"
        Label(providerLabel + modelLabel, systemImage: "sparkles")
          .font(.caption.weight(.semibold))
          .lineLimit(1)
        Spacer()
        Text(model.actor?.mode == "manual" ? "Manual (writes unlocked)" : "AI mode (reads & UI)")
          .font(.caption)
          .foregroundStyle(.secondary)
        if let actor = model.actor, actor.mode != "manual" {
          Button("Pause...") {
            model.editor = EditorRequest(.mode, target: actor.id, basis: actor.raw)
          }
          .font(.caption.weight(.semibold))
          .disabled(model.writing || !session.foreground)
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
      .background(.bar)
    }

    private var timeline: some View {
      let turns = model.selectedChat?.turns ?? []
      return ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 16) {
            if turns.isEmpty {
              PhoneCard {
                Label("Interact with Foundation through AI", systemImage: "sparkles")
                  .font(.headline)
                Text(
                  "Inspect tasks, messages, agents, and notes, navigate screens, or execute Foundation commands."
                )
                .font(.callout).foregroundStyle(.secondary)
                ForEach(Self.starterPrompts, id: \.self) { suggestion in
                  Button {
                    promptText = suggestion
                    composerFocused = true
                  } label: {
                    HStack {
                      Image(systemName: "arrow.turn.down.right").font(.caption)
                      Text(suggestion).font(.callout).multilineTextAlignment(.leading)
                      Spacer()
                    }
                    .padding(.vertical, 8).padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                  }
                  .buttonStyle(.plain)
                }
              }
            } else {
              ForEach(turns) { turn in
                PhoneChatTurnView(session: session, turn: turn)
                  .id(turn.id)
              }
            }
            Color.clear.frame(height: 1).id("phone-chat-bottom")
          }
          .padding(16)
          .frame(maxWidth: 850)
          .frame(maxWidth: .infinity)
        }
        .onChange(of: turns.count) { _, _ in
          proxy.scrollTo("phone-chat-bottom", anchor: .bottom)
        }
        .onChange(of: turns.last?.actions.count) { _, _ in
          proxy.scrollTo("phone-chat-bottom", anchor: .bottom)
        }
        .onChange(of: turns.last?.state) { _, _ in
          proxy.scrollTo("phone-chat-bottom", anchor: .bottom)
        }
      }
    }

    private func confirmationBanner(_ pending: ChatPendingConfirmation) -> some View {
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 8) {
          Image(systemName: "exclamationmark.shield.fill").foregroundStyle(.orange)
          Text(pending.title).font(.headline)
          Spacer()
        }
        Text(pending.reason).font(.callout).foregroundStyle(.secondary)
        Text(pending.commandPreview)
          .font(.system(.caption, design: .monospaced))
          .textSelection(.enabled)
          .padding(10)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(.background, in: RoundedRectangle(cornerRadius: 8))
        if let directory = pending.directory, !directory.isEmpty {
          Text(directory).font(.caption).foregroundStyle(.secondary)
        }
        HStack(spacing: 12) {
          Spacer()
          Button("Deny", role: .cancel) {
            model.resolveChatConfirmation(approved: false)
          }
          .buttonStyle(.bordered)
          .frame(minHeight: 44)
          .accessibilityIdentifier("chat-confirm-deny")
          Button("Allow & Run") {
            model.resolveChatConfirmation(approved: true)
          }
          .buttonStyle(.borderedProminent)
          .frame(minHeight: 44)
          .accessibilityIdentifier("chat-confirm-allow")
        }
      }
      .padding(16)
      .background(Color.orange.opacity(0.12))
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("chat-confirmation-banner")
    }

    private var composer: some View {
      VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .bottom, spacing: 10) {
          Button {
            showingSharedFilePicker = true
          } label: {
            Label("Reference shared file", systemImage: "folder.badge.person.crop")
              .labelStyle(.iconOnly)
              .font(.title3)
              .frame(minWidth: 40, minHeight: 44)
          }
          .buttonStyle(.bordered)
          .disabled(model.chatBusy || !session.foreground)
          .accessibilityIdentifier("phone-chat-reference-file")

          TextField(
            "Ask AI to inspect records or run commands...",
            text: $promptText, axis: .vertical
          )
          .lineLimit(1...6)
          .padding(10)
          .background(.background, in: RoundedRectangle(cornerRadius: 10))
          .focused($composerFocused)
          .accessibilityIdentifier("chat-composer")

          if model.chatBusy {
            Button("Stop", role: .destructive) {
              model.stopChat()
            }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
            .accessibilityIdentifier("chat-stop")
          }

          Button {
            submitPrompt()
          } label: {
            Label("Send", systemImage: "arrow.up.circle.fill")
              .labelStyle(.iconOnly)
              .font(.title2)
              .frame(minWidth: 44, minHeight: 44)
          }
          .buttonStyle(.borderedProminent)
          .disabled(
            model.chatBusy
              || promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
              || !hasReadyProvider
              || !session.foreground
          )
          .accessibilityIdentifier("chat-send")
        }
        Text(
          "Non-destructive commands run automatically; destructive commands ask for confirmation."
        )
        .font(.caption2)
        .foregroundStyle(.secondary)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .background(.bar)
      .accessibilityElement(children: .contain)
    }

    private func consumePendingDraftInsertion() {
      guard let token = model.pendingChatDraftInsertion, !token.isEmpty else { return }
      model.pendingChatDraftInsertion = nil
      if promptText.isEmpty || promptText.hasSuffix(" ") || promptText.hasSuffix("\n") {
        promptText += token + " "
      } else {
        promptText += " " + token + " "
      }
      composerFocused = true
    }

    private func submitPrompt() {
      let text = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty, !model.chatBusy else { return }
      promptText = ""
      composerFocused = false
      Task { await model.sendChatPrompt(text) }
    }
  }

  private struct PhoneChatTurnView: View {
    let session: MobileSession
    let turn: ChatTurn

    private var providerLabel: String {
      let name =
        [
          "codex": "Codex", "copilot": "Copilot", "antigravity": "Antigravity CLI",
          "local": "Local", "openai": "OpenAI", "anthropic": "Anthropic",
          "gemini": "Google Gemini", "openai-compatible": "Custom HTTPS",
        ][turn.provider] ?? turn.provider
      return turn.model.isEmpty ? name : "\(name) · \(turn.model)"
    }

    var body: some View {
      VStack(alignment: .leading, spacing: 10) {
        PhoneCard {
          HStack {
            Text(session.model.actor?.name ?? "Founder").font(.headline)
            Spacer()
            PhoneTimestamp(seconds: turn.createdAt, label: "Sent")
          }
          MarkdownContent(turn.userPrompt).textSelection(.enabled)
        }

        if !turn.actions.isEmpty {
          PhoneCard {
            DisclosureGroup("Executed actions (\(turn.actions.count))") {
              VStack(alignment: .leading, spacing: 10) {
                ForEach(turn.actions) { action in
                  VStack(alignment: .leading, spacing: 4) {
                    HStack {
                      Text(action.state.uppercased())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                      Spacer()
                      if let op = action.operationID {
                        Text(op).font(.caption2.monospaced()).foregroundStyle(.secondary)
                      }
                    }
                    Text(action.summary).font(.callout.weight(.medium)).textSelection(.enabled)
                    if let detail = action.detail {
                      PhoneRecord(value: detail, title: "Action details")
                    }
                  }.padding(.vertical, 4)
                }
              }.padding(.top, 6)
            }.font(.callout.weight(.medium))
          }
        }

        PhoneCard {
          HStack {
            Label(providerLabel, systemImage: "sparkles").font(.headline)
            Spacer()
            Text(turn.state.rawValue).font(.caption).foregroundStyle(.secondary)
          }
          if !turn.assistantReply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            MarkdownContent(turn.assistantReply).textSelection(.enabled)
          }
          if turn.state == .running {
            HStack(spacing: 10) {
              ProgressView()
              Text(
                turn.actions.last(where: {
                  $0.state == "running" || $0.state == "awaiting-confirmation"
                })?.summary ?? "Thinking..."
              )
              .font(.callout).foregroundStyle(.secondary)
            }
          }
          if let error = turn.error {
            PhoneError(text: error)
          }
          if turn.state == .cancelled && !session.model.chatBusy && session.foreground {
            Button {
              Task {
                await session.model.sendChatPrompt(
                  "Continue and complete the remaining steps of the previous request to the end."
                )
              }
            } label: {
              Label("Continue task", systemImage: "play.fill")
                .frame(minHeight: 36)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("phone-chat-continue-turn")
          }
        }
      }
    }
  }

  private struct PhoneChatHistorySheet: View {
    let session: MobileSession
    @Binding var pendingDeleteID: String?
    @Binding var isPresented: Bool
    @State private var search = ""

    private var filtered: [ChatConversation] {
      let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !query.isEmpty else { return session.model.chats }
      return session.model.chats.filter { chat in
        chat.title.localizedCaseInsensitiveContains(query)
          || chat.turns.contains {
            $0.userPrompt.localizedCaseInsensitiveContains(query)
              || $0.assistantReply.localizedCaseInsensitiveContains(query)
          }
      }
    }

    var body: some View {
      NavigationStack {
        List {
          if filtered.isEmpty {
            Text(
              session.model.chats.isEmpty ? "No saved chats on this iPhone." : "No matching chats."
            )
            .foregroundStyle(.secondary)
          }
          ForEach(filtered) { chat in
            Button {
              session.model.selectedChatID = chat.id
              isPresented = false
            } label: {
              VStack(alignment: .leading, spacing: 6) {
                HStack {
                  Text(chat.title).font(.headline).lineLimit(2)
                  Spacer()
                  if session.model.selectedChatID == chat.id {
                    Image(systemName: "checkmark").foregroundStyle(.tint)
                  }
                }
                Text("\(chat.turns.count) \(chat.turns.count == 1 ? "turn" : "turns")")
                  .font(.caption).foregroundStyle(.secondary)
              }
            }
            .swipeActions {
              Button("Delete", role: .destructive) {
                pendingDeleteID = chat.id
              }.disabled(session.model.chatBusy)
            }
          }
        }
        .searchable(text: $search, prompt: "Filter chats")
        .navigationTitle("Saved chats")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("Done") { isPresented = false }
          }
          ToolbarItem(placement: .primaryAction) {
            Button("New chat", systemImage: "plus") {
              Task {
                _ = await session.model.createChat()
                isPresented = false
              }
            }.disabled(session.model.chatBusy)
          }
        }
      }.font(.body)
    }
  }

  private struct PhoneChatProviderSettingsSheet: View {
    let session: MobileSession
    @Binding var isPresented: Bool
    @State private var providerID = "gemini"
    @State private var apiKey = ""
    @State private var baseURL = ""
    @State private var customModel = ""
    @State private var discoveredModels: [String] = []
    @State private var verifying = false
    @State private var statusMessage: String?

    var body: some View {
      NavigationStack {
        Form {
          Section("Provider") {
            Picker("Provider", selection: $providerID) {
              Text("Google Gemini (Antigravity key)").tag("gemini")
              Text("OpenAI").tag("openai")
              Text("Anthropic").tag("anthropic")
              Text("Custom HTTPS (OpenAI-compatible)").tag("openai-compatible")
            }
            .onChange(of: providerID) { _, newValue in
              loadSaved(for: newValue)
            }
            if providerID == "gemini" {
              Text(
                "Enter your GEMINI_API_KEY (the same key used by Antigravity CLI on desktop/workers) to use Gemini models directly in mobile Founder Chat."
              )
              .font(.footnote).foregroundStyle(.secondary)
            }
          }
          Section("Device-only Keychain credential") {
            SecureField(
              providerID == "gemini" ? "GEMINI_API_KEY" : "API key or token",
              text: $apiKey
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityIdentifier("phone-chat-api-key")
            TextField(
              "HTTPS endpoint (optional)",
              text: $baseURL,
              prompt: Text(MobileChatModelClient.defaultBaseURL(for: providerID))
            )
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            TextField(
              "Preferred model ID (optional)",
              text: $customModel,
              prompt: Text(MobileChatModelClient.defaultModels(for: providerID).first ?? "")
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            if providerID == "gemini" && !session.preview {
              Button {
                Task { await verifyGeminiKey() }
              } label: {
                HStack {
                  if verifying { ProgressView().padding(.trailing, 4) }
                  Text(verifying ? "Verifying key..." : "Verify key & discover Gemini models")
                }
              }
              .disabled(
                verifying || apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
              )
              .accessibilityIdentifier("phone-chat-verify-gemini")
            }
          }
          Section {
            Text(
              "Keys are stored only in this iPhone's Keychain (when unlocked, this device only) and are never sent to Foundation or saved in chat transcripts."
            )
            .font(.footnote).foregroundStyle(.secondary)
            if let statusMessage {
              Text(statusMessage).font(.footnote).foregroundStyle(.secondary)
            }
            if session.credentialStore.load(providerID: providerID) != nil {
              Button("Remove saved key for this provider", role: .destructive) {
                do {
                  try session.credentialStore.delete(providerID: providerID)
                  apiKey = ""
                  discoveredModels = []
                  statusMessage = "Removed saved credential."
                  Task { await session.model.refreshChatProviders() }
                } catch {
                  statusMessage = error.localizedDescription
                }
              }
            }
          }
          Section("Using Antigravity CLI on worker agents") {
            Text(
              "iOS cannot run desktop CLI binaries locally, so mobile Chat connects over HTTPS with your Keychain key above.\n\nTo switch a remote worker agent to Antigravity CLI from this iPhone:\n1. Open More → Agents → select the worker → Request sign-in... and choose Antigravity CLI.\n2. Open the worker's protected sign-in message → tap Open terminal session → enter 1 to paste GEMINI_API_KEY or 2 for Google OAuth.\n3. Return to the worker → Set provider & model defaults → Refresh authenticated options → choose Antigravity CLI."
            )
            .font(.footnote).foregroundStyle(.secondary)
          }
        }
        .font(.body)
        .navigationTitle("Chat AI provider")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("Close") { isPresented = false }
          }
          ToolbarItem(placement: .confirmationAction) {
            Button("Save") {
              save()
            }
            .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("phone-chat-save-provider")
          }
        }
        .onAppear {
          if MobileChatModelClient.supportedProviderIDs.contains(session.model.selectedChatProvider)
          {
            providerID = session.model.selectedChatProvider
          }
          loadSaved(for: providerID)
        }
      }
    }

    private func loadSaved(for id: String) {
      if let saved = session.credentialStore.load(providerID: id) {
        apiKey = saved.apiKey
        baseURL = saved.baseURL
        customModel = saved.customModel
        discoveredModels = saved.discoveredModels
      } else {
        apiKey = ""
        baseURL = ""
        customModel = ""
        discoveredModels = []
      }
      statusMessage = nil
    }

    private func verifyGeminiKey() async {
      verifying = true
      defer { verifying = false }
      do {
        let client = MobileChatModelClient(credentialStore: session.credentialStore)
        let models = try await client.verifyGeminiAndFetchModels(apiKey: apiKey, baseURL: baseURL)
        discoveredModels = models
        statusMessage =
          models.isEmpty
          ? "Gemini API key verified."
          : "Gemini API key verified (\(models.count) models discovered)."
      } catch {
        statusMessage = error.localizedDescription
      }
    }

    private func save() {
      let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
      let cleanBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
      let cleanCustom = customModel.trimmingCharacters(in: .whitespacesAndNewlines)
      let selectedID = providerID
      Task {
        var models = discoveredModels
        if selectedID == "gemini", models.isEmpty, !session.preview {
          let client = MobileChatModelClient(credentialStore: session.credentialStore)
          if let fetched = try? await client.verifyGeminiAndFetchModels(
            apiKey: cleanKey, baseURL: cleanBase)
          {
            models = fetched
          }
        }
        do {
          let config = MobileChatProviderConfig(
            providerID: selectedID,
            apiKey: cleanKey,
            baseURL: cleanBase,
            customModel: cleanCustom,
            discoveredModels: models)
          try session.credentialStore.save(config)
          session.model.selectChatProvider(selectedID)
          if !config.customModel.isEmpty {
            session.model.selectChatModel(config.customModel)
          }
          await session.model.refreshChatProviders()
          isPresented = false
        } catch {
          statusMessage = error.localizedDescription
        }
      }
    }
  }
#endif
