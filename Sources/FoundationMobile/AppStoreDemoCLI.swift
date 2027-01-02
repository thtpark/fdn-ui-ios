import Foundation
import FoundationCore

public struct AppStoreDemoChatModelClient: ChatModelClient, Sendable {
  public init() {}

  public func discoverProviders(cli: any AgentCLI, settings: ConnectionSettings) async
    -> [ChatProviderOption]
  {
    [
      ChatProviderOption(
        id: "gemini", version: "https", path: "keychain://works.fdn.mobile.chat/gemini",
        authentication: "authenticated",
        models: ["gemini-2.5-pro", "gemini-2.5-flash", "gemini-4-carbon"]),
      ChatProviderOption(
        id: "anthropic", version: "https", path: "keychain://works.fdn.mobile.chat/anthropic",
        authentication: "authenticated", models: ["claude-sonnet-4.5", "claude-opus-4.5"]),
      ChatProviderOption(
        id: "openai", version: "https", path: "keychain://works.fdn.mobile.chat/openai",
        authentication: "authenticated", models: ["gpt-5.3-codex", "gpt-5.4"]),
      ChatProviderOption(
        id: "copilot", version: "1.14.2", path: "/usr/local/bin/copilot",
        authentication: "authenticated", models: ["claude-sonnet-4.5", "gpt-5.3-codex"]),
    ]
  }

  public func complete(
    prompt: String, provider: ChatProviderOption, model: String, timeout: Int
  ) async throws -> String {
    let hasObservations = prompt.contains("EXECUTED_STEP_OBSERVATIONS_JSON")
    let requestLine =
      prompt.components(separatedBy: "\nCURRENT_FOUNDER_REQUEST\n").last?
      .components(separatedBy: "\nEXECUTED_STEP_OBSERVATIONS_JSON").first?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

    let envelope: ChatStepEnvelope
    if !hasObservations && requestLine.localizedCaseInsensitiveContains("reset kestrel runtime") {
      var action = ChatAction(type: "mutate")
      action.mutationKind = "runtimeReset"
      action.target = AppStoreDemoIDs.kestrel
      action.body = .object([
        "reason": .string("Clear cached CUDA context before Qwen 3.8 bf16 benchmark")
      ])
      envelope = ChatStepEnvelope(
        reply:
          "Preparing runtime reset on @\(AppStoreDemoIDs.kestrel) while preserving identity keys, journals, and retry budgets.",
        actions: [action])
    } else {
      envelope = ChatStepEnvelope(
        reply:
          "All 4 worker computers report healthy heartbeats and 2 tasks are ready for independent verification.",
        actions: [],
        done: true)
    }
    let data = try JSONEncoder().encode(envelope)
    return String(decoding: data, as: UTF8.self)
  }
}

public actor AppStoreDemoCLI: AgentCLI {
  private var agents: [JSONValue]
  private var projects: [JSONValue]
  private var tasks: [JSONValue]
  private var rooms: [JSONValue]
  private var roomMessages: [JSONValue]
  private var entries: [JSONValue]
  private var runs: [JSONValue]
  private var files: [JSONValue]
  private var fileBytes: [String: Data]
  private var publications: [JSONValue]
  private var mentions: [JSONValue]
  private var notes: [String: JSONValue] = [:]
  private var knowledge: [JSONValue]
  private var usageEvents: [JSONValue]
  private var agentOperations: [String: JSONValue] = [:]
  private var controlReceipts: [String: (Mutation, JSONValue)] = [:]
  private var observers: [UUID: AsyncThrowingStream<ObservationEvent, any Error>.Continuation] = [:]
  private var watchers: [UUID: AsyncThrowingStream<JSONValue, any Error>.Continuation] = [:]
  private var subscriptions: [ReadQuery] = []
  private let timestamp: Int64

  public init(now: Int64 = Int64(Date().timeIntervalSince1970)) {
    timestamp = now
    let topologyPNG = AppStoreDemoData.makeDiagramPNG(chart: false)
    let burnupPNG = AppStoreDemoData.makeDiagramPNG(chart: true)
    let builtFiles = AppStoreDemoData.sampleFiles(
      now: now, topologyPNG: topologyPNG, burnupPNG: burnupPNG)
    files = builtFiles
    fileBytes = [
      AppStoreDemoIDs.topologyFile: topologyPNG,
      AppStoreDemoIDs.burnupFile: burnupPNG,
    ]
    let archAttachment =
      builtFiles.first { $0.id == AppStoreDemoIDs.archPdfFile } ?? .object([:])
    projects = AppStoreDemoData.sampleProjects()
    tasks = AppStoreDemoData.sampleTasks(now: now, archAttachment: archAttachment)
    let seededRooms = AppStoreDemoData.sampleRoomsAndMessages(
      now: now, archAttachment: archAttachment)
    rooms = seededRooms.rooms
    roomMessages = seededRooms.messages
    entries = AppStoreDemoData.sampleEntries(now: now)
    runs = AppStoreDemoData.sampleRuns(now: now)
    publications = AppStoreDemoData.samplePublications(now: now)
    mentions = AppStoreDemoData.sampleMentions(now: now)
    let events = AppStoreDemoData.sampleUsageEvents(now: now)
    usageEvents = events
    let rawAgents = AppStoreDemoData.sampleAgents(now: now)
    agents = Self.attachUsages(to: rawAgents, events: events)
    knowledge = [
      .object([
        "id": .string("memory:release-gates"),
        "kind": .string("memory"),
        "name": .string("v0.4-release-gates"),
        "content": .string(
          "Require dual-pin mTLS verification on both US-West and EU-Central relays before tagging release builds."
        ),
        "revision": .integer(2),
        "selected": .bool(true),
        "archived": .bool(false),
        "updated_at": .integer(now - 3_600),
      ]),
      .object([
        "id": .string("memory:oncall-contacts"),
        "kind": .string("note"),
        "name": .string("signing-keychain-checklist"),
        "content": .string(
          "Verify Apple Distribution identity and Data Protection entitlement before exporting TestFlight archives."
        ),
        "revision": .integer(1),
        "selected": .bool(false),
        "archived": .bool(false),
        "updated_at": .integer(now - 14_400),
      ]),
    ]
  }

  private static func attachUsages(to list: [JSONValue], events: [JSONValue]) -> [JSONValue] {
    list.map { item in
      guard var obj = item.object, let id = item.id else { return item }
      let matching = events.filter { $0["agent_id"]?.string == id }
      if !matching.isEmpty {
        obj["usage"] = aggregateUsage(agentID: id, events: matching)
      }
      return .object(obj)
    }
  }

  private static func aggregateUsage(agentID: String, events: [JSONValue]) -> JSONValue {
    var micro: Int64 = 0
    var invs: Int64 = 0
    var inTok: Int64 = 0
    var cachedTok: Int64 = 0
    var outTok: Int64 = 0
    var reasonTok: Int64 = 0
    var totalTok: Int64 = 0
    var lastUsed: Int64 = 0
    var byProv: [String: (Int64, Int64, Int64)] = [:]
    for ev in events {
      let m = ev["micro_credits"]?.integer ?? 0
      let c = ev["invocations"]?.integer ?? 1
      let it = ev["input_tokens"]?.integer ?? 0
      let ct = ev["cached_input_tokens"]?.integer ?? 0
      let ot = ev["output_tokens"]?.integer ?? 0
      let rt = ev["reasoning_tokens"]?.integer ?? 0
      let tt = ev["total_tokens"]?.integer ?? (it + ot)
      let rec = ev["recorded_at"]?.integer ?? 0
      let p = ev["provider"]?.string ?? "copilot"
      micro += m
      invs += c
      inTok += it
      cachedTok += ct
      outTok += ot
      reasonTok += rt
      totalTok += tt
      if rec > lastUsed { lastUsed = rec }
      let prev = byProv[p] ?? (0, 0, 0)
      byProv[p] = (prev.0 + m, prev.1 + c, prev.2 + tt)
    }
    let providers: [JSONValue] = byProv.keys.sorted().map { p in
      let vals = byProv[p]!
      return .object([
        "provider": .string(p),
        "totals": .object([
          "micro_credits": .integer(vals.0),
          "credits": .string(CreditUsageTotalsRecord.formatMicroCredits(vals.0)),
          "invocations": .integer(vals.1),
          "input_tokens": .integer(0),
          "cached_input_tokens": .integer(0),
          "cache_write_tokens": .integer(0),
          "output_tokens": .integer(0),
          "reasoning_tokens": .integer(0),
          "total_tokens": .integer(vals.2),
        ]),
      ])
    }
    var fields: [String: JSONValue] = [
      "agent_id": .string(agentID),
      "revision": .integer(2),
      "totals": .object([
        "micro_credits": .integer(micro),
        "credits": .string(CreditUsageTotalsRecord.formatMicroCredits(micro)),
        "invocations": .integer(invs),
        "input_tokens": .integer(inTok),
        "cached_input_tokens": .integer(cachedTok),
        "cache_write_tokens": .integer(0),
        "output_tokens": .integer(outTok),
        "reasoning_tokens": .integer(reasonTok),
        "total_tokens": .integer(totalTok),
      ]),
      "by_provider": .array(providers),
    ]
    if lastUsed > 0 { fields["last_used_at"] = .integer(lastUsed) }
    return .object(fields)
  }

  public func query(_ query: ReadQuery) async throws -> CLIResponse {
    let data: JSONValue
    switch query.kind {
    case .foundationHistory, .serverHistory:
      return try await PreviewCLI().query(query)
    case .version:
      data = .object([
        "version": .string("0.3.80"),
        "commit": .string("94e2c1a8"),
        "api_version": .integer(2),
        "schema_version": .integer(2),
      ])
    case .help:
      data = .object([
        "commands": .array(
          [
            "status", "agent identity", "agent list", "task list", "message inbox", "message list",
            "message thread-page", "room list", "room show", "room create", "room change",
            "room messages", "room message", "room send", "room read", "room message-read",
            "note show", "discussion list", "discussion show", "task run",
            "agent diagnose", "agent reset", "agent repair", "agent restart", "agent recover-work", "agent operation",
            "local-model init", "local-model status", "watch", "observe",
            "agent add", "agent request-sign-in", "assistance grant", "assistance list",
            "announcement audience", "announcement send", "agent environment",
            "agent usage", "agent usage-report", "agent usage-query", "agent usage-reset",
            "file list", "file show", "file begin", "file downloaded",
            "publication list", "publication create", "publication change",
          ].map(JSONValue.string))
      ])
    case .identity:
      data = AppStoreDemoData.identityJSON()
    case .status:
      data = .object(["agent": agents[0], "local": localStatus()])
    case .work:
      data = localStatus()
    case .agents:
      data = .array(agents)
    case .agent:
      data = try find(agents, query.id)
    case .projects:
      data = .array(projects)
    case .project:
      data = try find(projects, query.id)
    case .tasks:
      data = page(
        tasks.filter {
          (query.project.isEmpty || $0["project_id"]?.string == query.project)
            && (query.assignee.isEmpty || $0["assignee_id"]?.string == query.assignee)
            && (query.status.isEmpty || $0["status"]?.string == query.status)
        })
    case .taskSummary:
      let filtered = tasks.filter {
        (query.project.isEmpty || $0["project_id"]?.string == query.project)
          && (query.assignee.isEmpty || $0["assignee_id"]?.string == query.assignee)
          && (query.archived || ($0["archived_at"]?.integer ?? 0) == 0)
      }
      let summary = TaskSummaryRecord.fromLoadedTasks(
        filtered, projectID: query.project, assigneeID: query.assignee,
        includeArchived: query.archived)
      data = .object([
        "project_id": .string(summary.projectID),
        "assignee_id": .string(summary.assigneeID),
        "include_archived": .bool(summary.includeArchived),
        "total": .integer(Int64(summary.total)),
        "backlog": .integer(Int64(summary.backlog)),
        "todo": .integer(Int64(summary.todo)),
        "in_progress": .integer(Int64(summary.inProgress)),
        "awaiting_verification": .integer(Int64(summary.awaitingVerification)),
        "done": .integer(Int64(summary.done)),
        "closed": .integer(Int64(summary.closed)),
        "by_status": .object(summary.byStatus.mapValues { .integer(Int64($0)) }),
        "server_observed_at": .integer(timestamp),
      ])
    case .task:
      data = try find(tasks, query.id)
    case .taskRecurrence:
      let target = try find(tasks, query.id)
      let rule = target["recurrence"]
      let hasRule = rule != nil && rule != .null
      var fields: [String: JSONValue] = [
        "task_id": .string(query.id),
        "configured": .bool(hasRule),
        "eligible": .bool(hasRule),
        "spec_generation": target["spec_generation"] ?? .integer(1),
        "schedule_revision": .integer(hasRule ? 2 : 0),
        "project_epoch": .integer(3),
        "server_observed_at": .integer(timestamp),
        "pending_due_count": .integer(0),
        "total_generated": .integer(hasRule ? 14 : 0),
      ]
      if let rule, hasRule {
        fields["rule"] = rule
        fields["next_due_at"] = .integer(timestamp + 28_800)
      }
      data = .object(fields)
    case .taskOccurrences:
      data = page([])
    case .taskHistory:
      let snap = try find(tasks, query.id)
      data = .array([
        .object([
          "sequence": .integer(2), "source_id": .string(query.id), "action": .string("complete"),
          "reason": .string("Submitted 48 passing dual-pin rotation checks for verification"),
          "snapshot": snap, "created_at": .integer(timestamp - 420),
          "actor_id": .string(AppStoreDemoIDs.atlas),
        ])
      ])
    case .runs:
      data = .array(runs.filter { $0["task_id"]?.string == query.id })
    case .run:
      data = try find(runs, query.id)
    case .discussion:
      data = page(entries.filter { $0["task_id"]?.string == query.id })
    case .entry:
      data = try find(entries, query.id)
    case .inbox:
      data = page([])
    case .rooms:
      data = .array(
        rooms.filter {
          (query.scope.isEmpty || $0["kind"]?.string == query.scope)
            && (query.project.isEmpty || $0["project_id"]?.string == query.project)
        })
    case .room:
      data = try find(rooms, query.id)
    case .roomMessages:
      let items = roomMessages.filter { $0["room_id"]?.string == query.id }.sorted {
        ($0["created_at"]?.integer ?? 0) > ($1["created_at"]?.integer ?? 0)
      }
      data = page(items)
    case .roomMessage:
      data = try find(roomMessages, query.id)
    case .mentions:
      data = page(mentions)
    case .note:
      data =
        notes[query.scope + query.id]
        ?? AppStoreDemoData.sampleNote(scope: query.scope, target: query.id, now: timestamp)
    case .noteHistory:
      let snap = AppStoreDemoData.sampleNote(scope: query.scope, target: query.id, now: timestamp)
      data = .array([
        .object([
          "sequence": .integer(14), "action": .string("set"),
          "reason": .string("Updated v0.4.0 release checklist"), "snapshot": snap,
        ])
      ])
    case .noteContext:
      data = .array([AppStoreDemoData.sampleNote(scope: "company", target: "", now: timestamp)])
    case .files:
      data = page(files)
    case .file:
      data = try find(files, query.id)
    case .fileChunk:
      guard let raw = fileBytes[query.id] else {
        throw CLIFailure(code: "not-found", message: "Binary content not cached in demo.")
      }
      let start = Int(query.offset ?? 0)
      let end = min(raw.count, start + FileAttachment.chunkSize)
      let slice = start < end ? raw.subdata(in: start..<end) : Data()
      data = .object([
        "file_id": .string(query.id),
        "offset": .integer(Int64(start)),
        "size": .integer(Int64(slice.count)),
        "sha256": .string(FileAttachment.digest(slice)),
        "data": .string(slice.base64EncodedString()),
      ])
    case .publications:
      data = page(
        publications.filter {
          (query.publicationKind?.isEmpty != false
            || $0["kind"]?.string == query.publicationKind)
        })
    case .publication:
      data = try find(publications, query.id)
    case .publicationVersions:
      let pub = try find(publications, query.id)
      data = page([
        .object([
          "id": pub["version_id"] ?? .string(""),
          "publication_id": pub["id"] ?? .string(""),
          "publication": pub,
        ])
      ])
    case .usage:
      _ = try find(agents, query.id)
      let matching = usageEvents.filter { $0["agent_id"]?.string == query.id }
      data = Self.aggregateUsage(agentID: query.id, events: matching)
    case .usageQuery:
      data = buildUsageQuery(agentFilter: query.id)
    case .environment:
      _ = try find(agents, query.id)
      data = AppStoreDemoData.sampleEnvironment(agentID: query.id, now: timestamp)
    case .modelOptions:
      _ = try find(agents, query.id)
      data = .object([
        "agent_id": .string(query.id),
        "server_observed_at": .integer(timestamp),
        "computers": .array([
          .object([
            "binding_id": .string(query.id),
            "device_name": .string("mac-studio-build-01"),
            "generation": .integer(3),
            "received_at": .integer(timestamp - 5),
            "stale": .bool(false),
            "observation": .object([
              "version": .integer(1),
              "observed_at": .integer(timestamp - 6),
              "providers": .array([
                .object([
                  "provider": .string("copilot"),
                  "authentication": .string("authenticated"),
                  "version": .string("1.14.2"),
                  "observed_at": .integer(timestamp - 6),
                  "models": .array([.string("claude-sonnet-4.5"), .string("gpt-5.3-codex")]),
                ]),
                .object([
                  "provider": .string("local"),
                  "authentication": .string("authenticated"),
                  "version": .string("0.40.16"),
                  "observed_at": .integer(timestamp - 6),
                  "models": .array([.string("qwen3.8:27b-q8_0"), .string("qwen3.8:27b-q4_K_M")]),
                ]),
              ]),
            ]),
          ])
        ]),
      ])
    case .diagnostics:
      let agent = try find(agents, query.id)
      data = AppStoreDemoData.sampleDiagnostics(agent: agent, now: timestamp)
    case .operation:
      data = try find(Array(agentOperations.values), query.id)
    case .knowledge:
      data = .array(knowledge)
    case .knowledgeItem:
      data = try find(knowledge, query.id)
    case .knowledgeHistory:
      data = .array([try find(knowledge, query.id)])
    case .devices:
      data = .array([
        AppStoreDemoData.identityJSON(),
        .object([
          "agent_id": .string(AppStoreDemoIDs.elena),
          "device_id": .string("device_bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"),
          "device_name": .string("Elena's MacBook Pro M4"),
          "instance_id": .string(AppStoreDemoIDs.instanceID),
          "generation": .integer(3),
          "owner_generation": .integer(3),
          "state": .string("active"),
        ]),
      ])
    case .events:
      data = page([
        .object([
          "sequence": .integer(48),
          "topic": .string("task.completed"),
          "title": .string("Atlas completed mTLS host-certificate pin rotation checks"),
          "source_id": .string(AppStoreDemoIDs.mtlsTask),
          "created_at": .integer(timestamp - 420),
        ]),
        .object([
          "sequence": .integer(47),
          "topic": .string("room.message"),
          "title": .string("Meridian posted TestFlight Build 31 verification summary"),
          "source_id": .string(AppStoreDemoIDs.releaseGroupRoom),
          "created_at": .integer(timestamp - 240),
        ]),
      ])
    case .retention:
      data = .object([
        "observed_at": .integer(timestamp),
        "database_bytes": .integer(48_234_496),
        "wal_bytes": .integer(1_048_576),
        "file_store_bytes": .integer(2_949_120),
        "file_store_files": .integer(7),
        "update_floor_sequence": .integer(1),
        "update_max_sequence": .integer(48),
        "reconcile_required_tasks": .integer(0),
        "quarantined_identities": .integer(0),
        "classes": .array([
          .object([
            "name": .string("events"), "rows": .integer(1_420), "payload_bytes": .integer(389_120),
            "prunable": .bool(true), "retention_policy": .string("90-day bounded window"),
          ])
        ]),
      ])
    case .guides:
      data = .object([
        "files": .array([
          .object(["path": .string("README.md")]), .object(["path": .string("COMMANDS.md")]),
        ]),
        "version": .string("0.3.80"),
      ])
    case .guide:
      data = .object([
        "path": .string(query.id),
        "content": .string(
          "# Foundation CLI & Mobile Guide\n\nInspect tasks, realtime rooms, shared notes, files, and per-agent diagnostics from your enrolled Founder device."
        ),
      ])
    case .sessions, .grants, .screens, .sharingSessions:
      data = .array([])
    default:
      data = .object([:])
    }
    return CLIResponse(data: data, operationID: nil, warnings: [])
  }

  private func buildUsageQuery(agentFilter: String) -> JSONValue {
    let matching = usageEvents.filter {
      agentFilter.isEmpty || $0["agent_id"]?.string == agentFilter
    }
    let agg = Self.aggregateUsage(agentID: agentFilter, events: matching)
    var perAgent: [String: [JSONValue]] = [:]
    for ev in matching {
      let aid = ev["agent_id"]?.string ?? ""
      perAgent[aid, default: []].append(ev)
    }
    let byAgent: [JSONValue] = perAgent.keys.sorted().map { aid in
      let sub = Self.aggregateUsage(agentID: aid, events: perAgent[aid] ?? [])
      let name = agents.first(where: { $0.id == aid })?["name"]?.string ?? aid
      return .object([
        "agent_id": .string(aid),
        "agent_name": .string(name),
        "totals": sub["totals"] ?? .object([:]),
        "by_provider": sub["by_provider"] ?? .array([]),
        "last_used_at": sub["last_used_at"] ?? .integer(timestamp - 600),
      ])
    }
    return .object([
      "start_at": .integer(timestamp - 6 * 86_400),
      "end_at": .integer(timestamp),
      "agent_id": .string(agentFilter),
      "server_observed_at": .integer(timestamp),
      "totals": agg["totals"] ?? .object([:]),
      "by_agent": .array(byAgent),
      "by_provider": agg["by_provider"] ?? .array([]),
      "events": .array(matching),
    ])
  }

  public func mutate(_ mutation: Mutation, operationID: String) async throws -> CLIResponse {
    var result: JSONValue = mutation.body
    switch mutation.kind {
    case .roomMessageRead:
      if let idx = roomMessages.firstIndex(where: { $0.id == mutation.target }) {
        var msg = roomMessages[idx].object ?? [:]
        var receipts = msg["read_by"]?.array ?? []
        if !receipts.contains(where: { $0["agent_id"]?.string == AppStoreDemoIDs.elena }) {
          receipts.append(
            .object(["agent_id": .string(AppStoreDemoIDs.elena), "read_at": .integer(timestamp)]))
        }
        msg["read_by"] = .array(receipts)
        roomMessages[idx] = .object(msg)
        result = roomMessages[idx]
      }
    case .roomRead:
      result = .object([
        "room_id": .string(mutation.target),
        "read_count": .integer(1),
        "read_at": .integer(timestamp),
      ])
    case .diagnosticRefresh, .sessionRepair, .runtimeReset, .nativeRestart, .recoverAgent, .localModelInit:
      try mutation.validate()
      if let (original, receipt) = controlReceipts[operationID] {
        guard original == mutation else {
          throw CLIFailure(code: "conflict", message: "The original operation has a different input.")
        }
        return CLIResponse(data: receipt, operationID: operationID, warnings: [])
      }
      let id =
        "agent_operation_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
      let ttl: Int64 = mutation.kind == .localModelInit ? 3600 : 900
      let kind: String
      switch mutation.kind {
      case .diagnosticRefresh: kind = "diagnostics"
      case .sessionRepair: kind = "session-recovery"
      case .runtimeReset: kind = "runtime-reset"
      case .nativeRestart: kind = "native-restart"
      case .recoverAgent: kind = "work-recovery"
      default: kind = "local-model-init"
      }
      var fields: [String: JSONValue] = [
        "version": .integer(1),
        "id": .string(id),
        "revision": .integer(1),
        "kind": .string(kind),
        "state": .string("queued"),
        "requester_id": .string(AppStoreDemoIDs.elena),
        "target_id": .string(mutation.target),
        "requester_generation": .integer(3),
        "target_generation": .integer(3),
        "reason": mutation.body["reason"] ?? .string("Founder maintenance control"),
        "created_at": .integer(timestamp),
        "expires_at": .integer(timestamp + ttl),
        "server_observed_at": .integer(timestamp),
      ]
      if mutation.kind == .recoverAgent {
        fields["expected_fence"] = .string(String(repeating: "c", count: 64))
      }
      result = .object(fields)
      agentOperations[id] = result
      controlReceipts[operationID] = (mutation, result)
    default:
      break
    }
    return CLIResponse(data: result, operationID: operationID, warnings: [])
  }

  public func runRead(arguments: [String]) async throws -> CLIResponse {
    CLIResponse(
      data: .object(["arguments": .array(arguments.map(JSONValue.string))]),
      operationID: nil, warnings: [])
  }

  public func watch(since: String?) -> AsyncThrowingStream<JSONValue, any Error> {
    let id = UUID()
    return AsyncThrowingStream { continuation in
      watchers[id] = continuation
      continuation.onTermination = { _ in Task { await self.removeWatcher(id) } }
    }
  }

  public func observations() -> AsyncThrowingStream<ObservationEvent, any Error> {
    let id = UUID()
    return AsyncThrowingStream { continuation in
      observers[id] = continuation
      continuation.yield(.connection(true))
      continuation.onTermination = { _ in Task { await self.removeObserver(id) } }
    }
  }

  public func setSubscriptions(_ queries: [ReadQuery]) async throws {
    subscriptions = Array(Set(queries.filter(\.subscribable)))
    for query in subscriptions {
      let response = try await self.query(query)
      for observer in observers.values { observer.yield(.snapshot(query, response)) }
    }
  }

  public func close() {
    for observer in observers.values { observer.finish() }
    observers.removeAll()
    subscriptions.removeAll()
  }

  private func removeObserver(_ id: UUID) { observers.removeValue(forKey: id) }
  private func removeWatcher(_ id: UUID) { watchers.removeValue(forKey: id) }

  private func page(_ items: [JSONValue]) -> JSONValue {
    .object(["items": .array(items)])
  }

  private func find(_ values: [JSONValue], _ id: String) throws -> JSONValue {
    guard let match = values.first(where: { $0.id == id }) else {
      throw CLIFailure(code: "not-found", message: "Item \(id) not found.")
    }
    return match
  }

  private func localStatus() -> JSONValue {
    .object([
      "daemon_running": .bool(true),
      "pending_invocations": .array([]),
      "session_fence": .object(["active": .bool(false)]),
      "work": .object([
        "state": .string("idle"),
        "mode": .string("manual"),
        "task_id": .string(AppStoreDemoIDs.mtlsTask),
        "blockers": .array([]),
        "pending_reports": .integer(0),
        "authentication_requests": .array([]),
        "activity_text": .string("Connected to us-west-prod"),
        "health": .object([
          "version": .integer(1),
          "pending_reports": .integer(0),
          "problems": .array([]),
          "phase": .string("idle"),
          "provider": .string("gemini"),
          "authentication": .string("authenticated"),
          "observed_at": .integer(timestamp - 5),
          "last_progress_at": .integer(timestamp - 45),
        ]),
      ]),
    ])
  }
}
