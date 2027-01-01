#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI

  struct PhoneAgents: View {
    let session: MobileSession
    @State private var search = ""
    private var model: AppModel { session.model }
    private var query: ReadQuery { ReadQuery(.agents) }

    private var filteredAgents: [JSONValue] {
      let items = model.resource(query).items
      let trimmed = search.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { return items }
      return items.filter { agent in
        (agent["name"]?.string ?? "").localizedCaseInsensitiveContains(trimmed)
          || (agent["status"]?["text"]?.string ?? "").localizedCaseInsensitiveContains(trimmed)
      }
    }

    var body: some View {
      VStack(spacing: 0) {
        PhoneStatusCallout(session: session)
        List {
          PhoneResource(state: model.resource(query)) { _ in
            if filteredAgents.isEmpty {
              Text("No matching agents.").foregroundStyle(.secondary)
            }
            ForEach(filteredAgents, id: \.id) { item in
              if let id = item.id {
                NavigationLink(value: MobileDestination.agent(id)) {
                  VStack(alignment: .leading, spacing: 4) {
                    HStack {
                      Text(item["name"]?.string ?? id).font(.headline)
                      if id == model.actor?.id {
                        Text("You").font(.caption).foregroundStyle(.secondary)
                      }
                      Spacer()
                      Text((item["mode"]?.string ?? "unknown").capitalized)
                        .font(.caption).foregroundStyle(.secondary)
                    }
                    if let status = item["status"]?["text"]?.string, !status.isEmpty {
                      Text(status).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                  }.padding(.vertical, 2)
                }
              }
            }
          }
        }
        .refreshable { await model.load(query) }
      }
      .searchable(text: $search, prompt: "Find an agent")
      .navigationTitle("Agents")
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          PhoneAccountToolbarButton(session: session)
        }
      }
    }
  }

  struct PhoneLibrary: View {
    let session: MobileSession
    var body: some View {
      VStack(spacing: 0) {
        PhoneStatusCallout(session: session)
        List {
          Section("Workspace") {
            NavigationLink(value: MobileDestination.files) {
              Label("Files", systemImage: "folder")
            }
            NavigationLink(value: MobileDestination.notes) {
              Label("Shared notes", systemImage: "note.text")
            }
            .accessibilityIdentifier("more-open-notes")
            NavigationLink(value: MobileDestination.publications) {
              Label("Publications", systemImage: "book")
            }
            NavigationLink(
              value: MobileDestination.records(ReadQuery(.events), title: "Shared activity")
            ) {
              Label("Activity", systemImage: "waveform.path.ecg")
            }
          }
          Section(session.deviceCopy.libraryLocalSectionTitle) {
            NavigationLink(value: MobileDestination.versionHistory) {
              Label("Version history", systemImage: "clock.arrow.circlepath")
            }
            .accessibilityIdentifier("library-open-version-history")
            NavigationLink(
              value: MobileDestination.records(
                ReadQuery(.knowledge), title: session.deviceCopy.privateKnowledgeTitle)
            ) {
              Label("Private knowledge", systemImage: "lock.doc")
            }
          }
        }
      }
      .navigationTitle("Library")
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          PhoneAccountToolbarButton(session: session)
        }
      }
    }
  }

  struct PhoneAccountSheet: View {
    let session: MobileSession
    @Environment(\.dismiss) private var dismiss
    @State private var sharing = false

    private var model: AppModel { session.model }

    private func openDestination(_ destination: MobileDestination) {
      dismiss()
      let currentTab = session.navigation.tab
      if session.navigation[path: currentTab].last != destination {
        session.navigation[path: currentTab].append(destination)
      }
    }

    var body: some View {
      NavigationStack {
        List {
          Section {
            if let actor = model.actor {
              VStack(alignment: .leading, spacing: 4) {
                Text(actor.name).font(.title3.bold())
                Text(
                  "\(actor.founder ? "Founder" : "Agent") · \(model.connected ? (actor.mode == "ai" ? "AI mode" : "Manual mode") : "Offline")"
                )
                .font(.subheadline).foregroundStyle(.secondary)
              }
              .padding(.vertical, 4)
            }
            Button {
              openDestination(.connection)
            } label: {
              HStack {
                Label("Connection & mode", systemImage: "link")
                Spacer()
                Text(model.connected ? "Connected" : "Offline")
                  .font(.subheadline).foregroundStyle(.secondary)
              }
            }
            if !model.connected {
              Button(session.busy ? "Connecting…" : "Reconnect") {
                Task { await session.connect() }
              }
              .disabled(session.busy)
            }
            if model.actor?.founder == true {
              Button {
                openDestination(.usage)
              } label: {
                HStack {
                  Label("Credit usage", systemImage: "creditcard")
                  Spacer()
                  if let raw = model.actor?.raw,
                    let summary = CreditUsageFormatting.compactSummary(from: raw)
                  {
                    Text(summary).font(.caption).foregroundStyle(.secondary)
                  }
                }
              }
              .accessibilityIdentifier("more-open-usage")
            }
          }

          Section("Devices & access") {
            if model.actor?.founder == true {
              Button {
                sharing = true
              } label: {
                Label(
                  "Live terminal & screen sharing", systemImage: "rectangle.connected.to.line.below"
                )
              }
              .disabled(!model.connected)
              Button {
                openDestination(.records(ReadQuery(.devices), title: "Founder devices"))
              } label: {
                Label("Founder devices", systemImage: "laptopcomputer.and.iphone")
              }
            }
            Button {
              openDestination(.records(ReadQuery(.sessions), title: "Session metadata"))
            } label: {
              Label("Sessions", systemImage: "terminal")
            }
            Button {
              openDestination(.records(ReadQuery(.grants), title: "Assistance metadata"))
            } label: {
              Label("Assistance grants", systemImage: "key")
            }
            if model.actor?.founder == true {
              Button {
                openDestination(.records(ReadQuery(.retention), title: "Server retention"))
              } label: {
                Label("Server retention", systemImage: "clock.arrow.circlepath")
              }
            }
            Button {
              openDestination(.diagnostics)
            } label: {
              Label("Agent diagnostics", systemImage: "stethoscope")
            }
          }

          Section(session.deviceCopy.thisDeviceSectionTitle) {
            Button {
              openDestination(.proposals)
            } label: {
              HStack {
                Label("Retained actions", systemImage: "tray.full")
                Spacer()
                if !model.unresolved.isEmpty {
                  Text("\(model.unresolved.count) unconfirmed")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                }
              }
            }
            Button {
              openDestination(.capabilities)
            } label: {
              Label("Runtime capabilities", systemImage: session.deviceCopy.symbolName)
            }
            Button {
              openDestination(.versionHistory)
            } label: {
              Label("Version history", systemImage: "clock.arrow.circlepath")
            }
            .accessibilityIdentifier("more-open-version-history")
            Button {
              openDestination(.help)
            } label: {
              Label("Help & offline guide", systemImage: "questionmark.circle")
            }
          }
        }
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("Done") { dismiss() }
          }
        }
        .sheet(isPresented: $sharing) { PhoneSharing(session: session) }
      }
    }
  }

  struct PhoneRecords: View {
    let session: MobileSession
    let query: ReadQuery
    let title: String
    private var model: AppModel { session.model }
    var body: some View {
      List {
        PhoneResource(state: model.resource(query)) { value in
          let items = value.array ?? value["items"]?.array
          if let items {
            let records = query.kind == .tasks ? TaskPriorityLevel.sorted(items) : items
            PhoneIdentifiedRecords(values: records, kind: query.kind) { item in
              PhoneRecordRow(session: session, query: query, item: item)
            }
            if items.isEmpty {
              Text("No records in this loaded result.").foregroundStyle(.secondary)
            }
          } else {
            PhoneRecord(value: value)
          }
          PhonePager(model: model, query: query)
        }
        if query.kind == .knowledge {
          PhoneAction(
            title: "New private knowledge", symbol: "plus", session: session,
            request: .init(.knowledge))
        }
        if query.kind == .projects {
          PhoneAction(
            title: "Create project", symbol: "plus", session: session,
            request: .init(.projectCreate))
        }
      }.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
  }

  private struct PhoneRecordRow: View {
    let session: MobileSession
    let query: ReadQuery
    let item: JSONValue
    var body: some View {
      if query.kind == .agents, let id = item.id {
        NavigationLink(value: MobileDestination.agent(id)) {
          VStack(alignment: .leading, spacing: 4) {
            HStack {
              Text(item["name"]?.string ?? id).font(.headline)
              Spacer()
              Text(item["mode"]?.string ?? "unknown").font(.caption).foregroundStyle(.secondary)
            }
            if let provider = item["preferences"]?["provider"]?.string, !provider.isEmpty {
              let modelName = item["preferences"]?["model"]?.string ?? ""
              let label =
                [
                  "codex": "Codex", "copilot": "Copilot", "antigravity": "Antigravity CLI",
                  "local": "Local",
                ][provider] ?? provider
              Text(modelName.isEmpty ? label : "\(label) · \(modelName)")
                .font(.caption).foregroundStyle(.secondary)
            }
            if let usageText = CreditUsageFormatting.compactSummary(from: item) {
              Label(usageText, systemImage: "creditcard")
                .font(.caption).foregroundStyle(.secondary)
            }
          }
        }
      } else if query.kind == .projects, let id = item.id {
        NavigationLink(item["name"]?.string ?? id, value: MobileDestination.project(id))
      } else if query.kind == .tasks, let id = item.id {
        NavigationLink(value: MobileDestination.task(id, list: query)) {
          TaskIssueRow(
            task: item, project: session.model.name(for: item["project_id"]?.string),
            assignee: session.model.name(for: item["assignee_id"]?.string))
        }
      } else {
        VStack(alignment: .leading, spacing: 12) {
          if let name = item["name"]?.string ?? item["text"]?.string ?? item["title"]?.string {
            Text(name).font(.headline)
          }
          if let time = item["created_at"]?.integer ?? item["updated_at"]?.integer {
            PhoneTimestamp(seconds: time, label: "Recorded")
          }
          if query.kind == .sessions, let expiry = item["expires_at"]?.integer {
            if expiry > 0 {
              PhoneTimestamp(seconds: expiry, label: "Expires")
            } else if (item["grant_id"]?.string ?? "").isEmpty {
              Text("Lifetime: Permanent").font(.caption).foregroundStyle(.secondary)
            }
          }
          PhoneRecord(value: item)
          if query.kind == .knowledge, let id = item.id {
            PhoneAction(
              title: "Edit local record", symbol: "pencil", session: session,
              request: .init(.knowledge, target: id, basis: item))
            NavigationLink(
              "Retained history",
              value: MobileDestination.records(
                ReadQuery(.knowledgeHistory, id: id), title: "Private history"))
          }
          if query.kind == .mentions, let id = item["entry_id"]?.string ?? item.id {
            EntityLink(id, title: "Discussion entry")
            PhoneAction(
              title: "Acknowledge this generation", symbol: "checkmark.bubble",
              session: session, request: .init(.mention, target: id, basis: item))
          }
        }.padding(.vertical, 8)
      }
    }
  }

  struct PhoneAgent: View {
    let session: MobileSession
    let id: String
    @State private var sharing = false
    private var query: ReadQuery { ReadQuery(.agent, id: id) }
    var body: some View {
      List {
        PhoneResource(state: session.model.resource(query)) { agent in
          Section {
            VStack(alignment: .leading, spacing: 6) {
              HStack {
                Text(agent["name"]?.string ?? id).font(.title2.bold())
                Spacer()
                Text((agent["mode"]?.string ?? "unknown").capitalized)
                  .font(.caption.weight(.semibold))
                  .padding(.horizontal, 8).padding(.vertical, 3)
                  .background(Color.secondary.opacity(0.12), in: Capsule())
              }
              if let statusText = agent["status"]?["text"]?.string, !statusText.isEmpty {
                Text(statusText).font(.subheadline).foregroundStyle(.secondary)
              }
            }
            .padding(.vertical, 4)

            if id != session.model.actor?.id && agent["active"]?.boolean == true {
              Button {
                Task {
                  do {
                    let room = try await session.model.openDirectRoom(with: id)
                    session.navigation.tab = .messages
                    session.navigation.paths[.messages] = [.room(room.id)]
                  } catch {
                    session.model.notice = error.localizedDescription
                  }
                }
              } label: {
                Label(
                  "Message \(agent["name"]?.string ?? "agent")",
                  systemImage: "bubble.left.and.bubble.right"
                )
                .frame(maxWidth: .infinity)
              }
              .buttonStyle(.borderedProminent)
              .disabled(!session.manualAvailable || session.model.writing)
            } else if id == session.model.actor?.id {
              PhoneAction(
                title: "Edit public status", symbol: "text.bubble", session: session,
                request: .init(.status, target: id, basis: agent))
            }
          }

          Section("Status & controls") {
            if session.model.canReadDiagnostics(id) {
              NavigationLink(value: MobileDestination.agentDiagnostics(id)) {
                Label("Diagnostics", systemImage: "stethoscope")
              }
              .accessibilityIdentifier("open-agent-diagnostics")
            }
            if session.model.actor?.founder == true {
              PhoneAction(
                title: agent["mode"]?.string == "ai" ? "Pause to manual" : "Resume AI",
                symbol: "pause.circle",
                session: session, request: .init(.mode, target: id, basis: agent))
            }
            if session.model.actor?.founder == true || id == session.model.actor?.id {
              let providerLabel =
                agent["preferences"]?["provider"]?.string.flatMap { $0.isEmpty ? nil : $0 }
                ?? "Worker default"
              let modelLabel = agent["preferences"]?["model"]?.string ?? ""
              Menu {
                Button("Set provider & model defaults…", systemImage: "slider.horizontal.3") {
                  session.model.editor = .init(.preferences, target: id, basis: agent)
                }
                .disabled(!session.manualAvailable)
                if session.model.actor?.founder == true {
                  if id != session.model.actor?.id {
                    Button("Ask agent to choose a model…", systemImage: "sparkles") {
                      session.model.editor = .init(.modelRequest, target: id, basis: agent)
                    }
                    .disabled(!session.manualAvailable)
                  }
                  Divider()
                  let preferredProvider = agent["preferences"]?["provider"]?.string ?? ""
                  Button("Request sign-in…", systemImage: "key") {
                    session.model.editor = .init(
                      .signInRequest, target: id,
                      basis: ["codex", "copilot", "antigravity"].contains(preferredProvider)
                        ? .object(["provider": .string(preferredProvider)]) : nil)
                  }
                  .disabled(!session.model.founderAgentControlsAvailable)
                  Button("Initialize local model…", systemImage: "cpu") {
                    session.model.pendingAgentControl = .localModelInit
                    session.navigation.openAgentDiagnostics(id)
                  }
                  .disabled(!(session.foreground && session.model.founderAgentControlsAvailable))
                  .accessibilityIdentifier("phone-agent-local-model-init")
                }
              } label: {
                HStack {
                  Label("Model & sign-in", systemImage: "key")
                  Spacer()
                  Text(modelLabel.isEmpty ? providerLabel : "\(providerLabel) · \(modelLabel)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
              }
            }
            if session.model.actor?.founder == true && id != session.model.actor?.id {
              Button {
                sharing = true
              } label: {
                Label("Screen & terminal", systemImage: "rectangle.connected.to.line.below")
              }
              .disabled(!session.model.connected)
            }
          }

          Section("Credit usage") {
            AgentCreditUsageCard(
              model: session.model,
              agentID: id,
              onReset: { basis in
                session.model.editor = .init(.usageReset, target: id, basis: basis)
              },
              onOpenDateRange: {
                session.navigation.openCreditUsage(agentID: id, model: session.model)
              })
          }

          Section {
            DisclosureGroup("Computer & software") {
              PhoneAgentEnvironment(session: session, agentID: id)
            }
            DisclosureGroup("Technical details") {
              PhoneRecord(value: agent)
            }
          }
        }
      }
      .navigationTitle("Agent")
      .sheet(isPresented: $sharing) { PhoneSharing(session: session) }
    }
  }

  struct PhoneCreditUsage: View {
    let session: MobileSession
    var body: some View {
      ScrollView {
        FounderCreditUsageExplorer(model: session.model) { agentID, basis in
          session.model.editor = .init(.usageReset, target: agentID, basis: basis)
        }
        .padding(16)
      }
      .background(Color(.systemGroupedBackground))
      .navigationTitle("Credit usage")
      .navigationBarTitleDisplayMode(.inline)
    }
  }

  struct PhoneProject: View {
    let session: MobileSession
    let id: String
    private var query: ReadQuery { ReadQuery(.project, id: id) }
    var body: some View {
      List {
        PhoneResource(state: session.model.resource(query)) { project in
          Text(project["name"]?.string ?? id).font(.title.bold())
          if let description = project["description"]?.string,
            !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          {
            MarkdownContent(description).textSelection(.enabled)
          }
          if session.model.actor?.founder == true
            || project["delegates"]?.array?.contains(.string(session.model.actor?.id ?? "")) == true
          {
            Button("Announce to this project") {
              session.model.announcement = AnnouncementRequest(scope: "project", project: id)
            }.disabled(!session.manualAvailable || project["archived"]?.boolean == true)
          }
          if id != "project_adhoc" && project["archived"]?.boolean != true {
            NavigationLink(value: MobileDestination.room(RoomRecord.projectRoomID(id))) {
              Label("Open project chat room", systemImage: "bubble.left.and.bubble.right")
            }
          }
          ProjectSupportRoutes(model: session.model, project: project)
          PhoneAction(
            title: "Edit project", symbol: "pencil", session: session,
            request: .init(.projectEdit, target: id, basis: project))
          NavigationLink(
            "Project tasks",
            value: MobileDestination.records(
              ReadQuery(.tasks, project: id), title: "Project tasks"))
          NavigationLink(
            "Shared note and context",
            value: MobileDestination.records(
              ReadQuery(.note, id: id, scope: "project"), title: "Project note"))
          PhoneRecord(value: project)
        }
      }.navigationTitle("Project")
    }
  }

  struct PhoneProposals: View {
    let session: MobileSession
    @State private var failure: String?
    var body: some View {
      List {
        if !session.model.unresolved.isEmpty {
          Text("Reconcile the original actions. Do not send replacements.").font(.footnote)
            .foregroundStyle(.secondary)
        }
        if session.model.proposals.isEmpty {
          Text("No retained actions.").foregroundStyle(.secondary)
        }
        if let failure { PhoneError(text: failure) }
        ForEach(session.model.proposals) { proposal in
          VStack(alignment: .leading, spacing: 12) {
            Text(proposal.mutation.kind.rawValue).font(.headline)
            Text(proposal.id).font(.caption).textSelection(.enabled)
            Text(proposal.state.rawValue)
            Text(proposal.createdAt.formatted(date: .abbreviated, time: .standard)).font(.caption)
            if let fault = proposal.failure { PhoneError(text: fault.message) }
            if proposal.mutation.exactReplaySupported,
              [.prepared, .sending, .uncertain].contains(proposal.state)
            {
              Button("Reconcile exact original action") {
                Task {
                  do { try await session.model.replay(proposal) } catch {
                    failure = error.localizedDescription
                  }
                }
              }.disabled(
                !session.manualAvailable
                  && !(proposal.mutation.kind == .messageRead && session.foreground
                    && session.model.messageReadAvailable)
                  && !(proposal.mutation.kind == .signInRequest && session.foreground
                    && session.model.founderAgentControlsAvailable)
              )
            }
            if let result = proposal.result { PhoneRecord(value: result, title: "Retained result") }
          }.padding(.vertical, 10)
        }
      }.navigationTitle("Retained actions")
    }
  }

  struct PhoneHelp: View {
    let session: MobileSession
    var body: some View {
      List {
        Text(
          "The embedded guide describes the version-matched Foundation source. Desktop provider and service commands are not mobile capabilities."
        )
        .font(.footnote).foregroundStyle(.secondary)
        PhoneResource(state: session.model.resource(ReadQuery(.guides))) { value in
          PhoneIdentifiedRecords(values: value["files"]?.array ?? [], kind: .guides) { file in
            if let path = file["path"]?.string {
              NavigationLink(path, value: MobileDestination.guide(path))
            }
          }
        }
      }.navigationTitle("Offline guide").task {
        await session.prepareOffline()
        await session.model.loadOffline(ReadQuery(.guides))
      }
    }
  }

  struct PhoneGuide: View {
    let session: MobileSession
    let path: String
    var body: some View {
      ScrollView {
        PhoneResource(state: session.model.resource(ReadQuery(.guide, id: path))) {
          MarkdownContent($0["content"]?.string ?? "Content not supplied").padding(20)
        }
      }.navigationTitle(path).task { await session.model.loadOffline(ReadQuery(.guide, id: path)) }
    }
  }

  struct PhoneCapabilities: View {
    let session: MobileSession
    var body: some View {
      List {
        Section("Supported foreground host") {
          Text("Independent Founder-device keys and pinned SSH / mutual TLS.")
          Text("Read-only entity observation, manual content and exact proposal reconciliation.")
          Text("App-container private state, drafts and local knowledge.")
        }
        Section("Explicitly unavailable") {
          Text("Background daemon, provider execution/login, shells, Git tools and task claims.")
          Text(
            "Desktop workspaces, inventory, native upgrade receivers and host-service control."
          )
          Text("Always-on inbox delivery, APNs relay and another device's private data.")
        }
        if let runtime = session.runtimeStatus {
          PhoneRecord(value: runtime, title: "Actual local runtime")
        }
      }.navigationTitle("Runtime capabilities")
    }
  }
#endif
