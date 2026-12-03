#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI

  struct PhoneMore: View {
    let session: MobileSession
    @State private var sharing = false
    var body: some View {
      List {
        if session.model.actor?.founder == true {
          Button {
            session.navigation.tab = .chat
          } label: {
            Label("AI Chat", systemImage: "sparkles")
          }
          .accessibilityIdentifier("more-open-chat")
          NavigationLink("Credit usage", value: MobileDestination.usage)
            .accessibilityIdentifier("more-open-usage")
        }
        NavigationLink("Agent diagnostics", value: MobileDestination.diagnostics)
        Section("Shared Foundation") {
          NavigationLink("Shared notes", value: MobileDestination.notes)
            .accessibilityIdentifier("more-open-notes")
          if session.model.actor?.founder == true {
            Button("Live terminal & screen sharing") { sharing = true }
              .disabled(!session.model.connected)
          }
          NavigationLink("Files", value: MobileDestination.files)
          NavigationLink("Diaries, skills & ideas", value: MobileDestination.publications)
          if session.model.announcementAuthorityAvailable {
            Button("Announce to all agents") { session.model.announcement = AnnouncementRequest() }
              .disabled(!session.manualAvailable)
          }
          NavigationLink(
            "Agents", value: MobileDestination.records(ReadQuery(.agents), title: "Agents"))
          NavigationLink(
            "Projects", value: MobileDestination.records(ReadQuery(.projects), title: "Projects"))
          NavigationLink(
            "Activity",
            value: MobileDestination.records(ReadQuery(.events), title: "Shared activity"))
          NavigationLink(
            "Mentions",
            value: MobileDestination.records(ReadQuery(.mentions), title: "Your mentions"))
          NavigationLink(
            "Founder devices",
            value: MobileDestination.records(ReadQuery(.devices), title: "Founder devices"))
          if session.model.actor?.founder == true {
            NavigationLink(
              "Server retention",
              value: MobileDestination.records(ReadQuery(.retention), title: "Server retention"))
          }
          NavigationLink(
            "Sessions",
            value: MobileDestination.records(ReadQuery(.sessions), title: "Session metadata"))
          NavigationLink(
            "Assistance grants",
            value: MobileDestination.records(ReadQuery(.grants), title: "Assistance metadata"))
        }
        Section("This iPhone") {
          NavigationLink("Connection and identity", value: MobileDestination.connection)
          NavigationLink(
            "Private local knowledge",
            value: MobileDestination.records(
              ReadQuery(.knowledge), title: "Private to this iPhone"))
          NavigationLink("Retained actions", value: MobileDestination.proposals)
          NavigationLink("Offline guide", value: MobileDestination.help)
          NavigationLink("Runtime capabilities", value: MobileDestination.capabilities)
        }
      }.navigationTitle("More")
        .sheet(isPresented: $sharing) { PhoneSharing(session: session) }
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
            PhoneIdentifiedRecords(values: items, kind: query.kind) { item in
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
        NavigationLink(item["title"]?.string ?? id, value: MobileDestination.task(id, list: query))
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
    private var query: ReadQuery { ReadQuery(.agent, id: id) }
    var body: some View {
      List {
        PhoneResource(state: session.model.resource(query)) { agent in
          Text(agent["name"]?.string ?? id).font(.title.bold())
          Text("Mode: \(agent["mode"]?.string ?? "Unknown")")
          LabeledContent(
            "Default provider",
            value: agent["preferences"]?["provider"]?.string.flatMap { $0.isEmpty ? nil : $0 }
              ?? "Worker local default")
          LabeledContent(
            "Preferred model",
            value: agent["preferences"]?["model"]?.string.flatMap { $0.isEmpty ? nil : $0 }
              ?? ((agent["preferences"]?["provider"]?.string ?? "").isEmpty
                ? "Worker local default" : "Provider-selected"))
          if session.model.actor?.founder == true || id == session.model.actor?.id {
            PhoneAction(
              title: "Set provider & model defaults", symbol: "slider.horizontal.3",
              session: session, request: .init(.preferences, target: id, basis: agent))
          }
          if session.model.actor?.founder == true {
            if id != session.model.actor?.id {
              PhoneAction(
                title: "Ask agent to choose a model", symbol: "sparkles",
                session: session, request: .init(.modelRequest, target: id, basis: agent))
            }
            PhoneAction(
              title: agent["mode"]?.string == "ai" ? "Pause to manual" : "Resume AI",
              symbol: "pause.circle",
              session: session, request: .init(.mode, target: id, basis: agent))
            let preferredProvider = agent["preferences"]?["provider"]?.string ?? ""
            PhoneAction(
              title: "Request sign-in...",
              symbol: "key",
              session: session,
              request: .init(
                .signInRequest, target: id,
                basis: ["codex", "copilot", "antigravity"].contains(preferredProvider)
                  ? .object(["provider": .string(preferredProvider)]) : nil))
            Button {
              session.model.pendingAgentControl = .localModelInit
              session.navigation.openAgentDiagnostics(id)
            } label: {
              Label("Initialize local model...", systemImage: "cpu")
            }
            .disabled(!(session.foreground && session.model.founderAgentControlsAvailable))
            .accessibilityIdentifier("phone-agent-local-model-init")
          }
          if id == session.model.actor?.id {
            PhoneAction(
              title: "Edit public status", symbol: "text.bubble", session: session,
              request: .init(.status, target: id, basis: agent))
          }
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
                systemImage: "bubble.left.and.bubble.right")
            }
            .disabled(!session.manualAvailable || session.model.writing)
          }
          if session.model.canReadDiagnostics(id) {
            NavigationLink("Agent diagnostics", value: MobileDestination.agentDiagnostics(id))
              .accessibilityIdentifier("open-agent-diagnostics")
          }
          PhoneRecord(value: agent)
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
        PhoneAgentEnvironment(session: session, agentID: id)
      }.navigationTitle("Agent")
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
