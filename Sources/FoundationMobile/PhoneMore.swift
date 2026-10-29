#if os(iOS)
  import FoundationCore
  import SwiftUI

  struct PhoneMore: View {
    let session: MobileSession
    var body: some View {
      List {
        Section("Shared Foundation") {
          NavigationLink("Agents") {
            PhoneRecords(session: session, query: ReadQuery(.agents), title: "Agents")
          }
          NavigationLink("Projects") {
            PhoneRecords(session: session, query: ReadQuery(.projects), title: "Projects")
          }
          NavigationLink("Activity") {
            PhoneRecords(session: session, query: ReadQuery(.events), title: "Shared activity")
          }
          NavigationLink("Mentions") {
            PhoneRecords(session: session, query: ReadQuery(.mentions), title: "Your mentions")
          }
          NavigationLink("Founder devices") {
            PhoneRecords(session: session, query: ReadQuery(.devices), title: "Founder devices")
          }
          NavigationLink("Sessions") {
            PhoneRecords(session: session, query: ReadQuery(.sessions), title: "Session metadata")
          }
          NavigationLink("Assistance grants") {
            PhoneRecords(session: session, query: ReadQuery(.grants), title: "Assistance metadata")
          }
        }
        Section("This iPhone") {
          NavigationLink("Connection and identity") { PhoneConnection(session: session) }
          NavigationLink("Private local knowledge") {
            PhoneRecords(
              session: session, query: ReadQuery(.knowledge), title: "Private to this iPhone")
          }
          NavigationLink("Retained actions") { PhoneProposals(session: session) }
          NavigationLink("Offline guide") { PhoneHelp(session: session) }
          NavigationLink("Runtime capabilities") { PhoneCapabilities(session: session) }
        }
      }.navigationTitle("More")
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
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
              if query.kind == .agents, let id = item.id {
                NavigationLink(item["name"]?.string ?? id) { PhoneAgent(session: session, id: id) }
              } else if query.kind == .projects, let id = item.id {
                NavigationLink(item["name"]?.string ?? id) {
                  PhoneProject(session: session, id: id)
                }
              } else if query.kind == .tasks, let id = item.id {
                NavigationLink(item["title"]?.string ?? id) {
                  PhoneTaskDetail(session: session, id: id, listQuery: query)
                }
              } else {
                VStack(alignment: .leading, spacing: 12) {
                  if let name = item["name"]?.string ?? item["text"]?.string
                    ?? item["title"]?.string
                  {
                    Text(name).font(.headline)
                  }
                  if let time = item["created_at"]?.integer ?? item["updated_at"]?.integer {
                    PhoneTimestamp(seconds: time, label: "Recorded")
                  }
                  PhoneRecord(value: item)
                  if query.kind == .knowledge, let id = item.id {
                    PhoneAction(
                      title: "Edit local record", symbol: "pencil", session: session,
                      request: .init(.knowledge, target: id, basis: item))
                    NavigationLink("Retained history") {
                      PhoneRecords(
                        session: session, query: ReadQuery(.knowledgeHistory, id: id),
                        title: "Private history")
                    }
                  }
                  if query.kind == .mentions, let id = item["entry_id"]?.string ?? item.id {
                    PhoneAction(
                      title: "Acknowledge this generation", symbol: "checkmark.bubble",
                      session: session, request: .init(.mention, target: id, basis: item))
                  }
                }.padding(.vertical, 8)
              }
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
        .task(id: query) {
          model.section = .diagnostics
          model.activeQueries = [query]
          await model.load(query)
        }
    }
  }

  private struct PhoneAgent: View {
    let session: MobileSession
    let id: String
    private var query: ReadQuery { ReadQuery(.agent, id: id) }
    var body: some View {
      List {
        PhoneResource(state: session.model.resource(query)) { agent in
          Text(agent["name"]?.string ?? id).font(.title.bold())
          Text("Mode: \(agent["mode"]?.string ?? "Unknown")")
          Text(
            "Automation mode is shared across this actor's devices. Pausing is not proof that existing work has stopped."
          )
          .font(.footnote).foregroundStyle(.secondary)
          if session.model.actor?.founder == true {
            PhoneAction(
              title: agent["mode"]?.string == "ai" ? "Pause to manual" : "Resume AI",
              symbol: "pause.circle",
              session: session, request: .init(.mode, target: id, basis: agent))
          }
          if id == session.model.actor?.id {
            PhoneAction(
              title: "Edit public status", symbol: "text.bubble", session: session,
              request: .init(.status, target: id, basis: agent))
          }
          NavigationLink("Saved shared-agent diagnostics") {
            PhoneRecords(
              session: session, query: ReadQuery(.diagnostics, id: id), title: "Saved diagnostics")
          }
          PhoneRecord(value: agent)
        }
      }.navigationTitle("Agent").task {
        session.model.section = .agents
        session.model.activeQueries = [query]
        await session.model.load(query)
      }
    }
  }

  private struct PhoneProject: View {
    let session: MobileSession
    let id: String
    private var query: ReadQuery { ReadQuery(.project, id: id) }
    var body: some View {
      List {
        PhoneResource(state: session.model.resource(query)) { project in
          Text(project["name"]?.string ?? id).font(.title.bold())
          Text(project["description"]?.string ?? "Description not supplied").textSelection(.enabled)
          PhoneAction(
            title: "Edit project", symbol: "pencil", session: session,
            request: .init(.projectEdit, target: id, basis: project))
          NavigationLink("Project tasks") {
            PhoneRecords(
              session: session, query: ReadQuery(.tasks, project: id), title: "Project tasks")
          }
          NavigationLink("Shared note and context") {
            PhoneRecords(
              session: session, query: ReadQuery(.note, id: id, scope: "project"),
              title: "Project note")
          }
          PhoneRecord(value: project)
        }
      }.navigationTitle("Project").task {
        session.model.section = .projects
        session.model.activeQueries = [query]
        await session.model.load(query)
      }
    }
  }

  struct PhoneProposals: View {
    let session: MobileSession
    @State private var failure: String?
    var body: some View {
      List {
        Text(
          "Outcome unknown is not failure or success. Reconcile the original proposal; never create a replacement automatically."
        )
        .font(.footnote).foregroundStyle(.secondary)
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
              }.disabled(!session.manualAvailable)
            }
            if let result = proposal.result { PhoneRecord(value: result, title: "Retained result") }
          }.padding(.vertical, 10)
        }
      }.navigationTitle("Retained actions")
    }
  }

  private struct PhoneHelp: View {
    let session: MobileSession
    var body: some View {
      List {
        Text(
          "The embedded guide describes the version-matched Foundation source. Desktop provider and service commands are not mobile capabilities."
        )
        .font(.footnote).foregroundStyle(.secondary)
        PhoneResource(state: session.model.resource(ReadQuery(.guides))) { value in
          ForEach(Array((value["files"]?.array ?? []).enumerated()), id: \.offset) { _, file in
            if let path = file["path"]?.string {
              NavigationLink(path) { PhoneGuide(session: session, path: path) }
            }
          }
        }
      }.navigationTitle("Offline guide").task {
        await session.prepareOffline()
        await session.model.loadOffline(ReadQuery(.guides))
      }
    }
  }

  private struct PhoneGuide: View {
    let session: MobileSession
    let path: String
    var body: some View {
      ScrollView {
        PhoneResource(state: session.model.resource(ReadQuery(.guide, id: path))) {
          Text($0["content"]?.string ?? "Content not supplied").textSelection(.enabled).padding(20)
        }
      }.navigationTitle(path).task { await session.model.loadOffline(ReadQuery(.guide, id: path)) }
    }
  }

  private struct PhoneCapabilities: View {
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
            "Desktop workspaces, inventory, VNC/terminal viewers, native receivers and host-service control."
          )
          Text("Always-on inbox delivery, APNs relay and another device's private data.")
        }
        if let runtime = session.runtimeStatus {
          PhoneRecord(value: runtime, title: "Actual local runtime")
        }
        Text(
          "A simulator build is not physical-device, production, App Store or live-provider qualification."
        )
        .font(.footnote).foregroundStyle(.secondary)
      }.navigationTitle("Runtime capabilities")
    }
  }
#endif
