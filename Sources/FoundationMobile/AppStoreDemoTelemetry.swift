import Foundation
import FoundationCore

extension AppStoreDemoData {
  static func sampleEntries(now: Int64) -> [JSONValue] {
    let e1 = "entry_000000000000000000000000000003e8"
    let e2 = "entry_000000000000000000000000000003e9"
    let e3 = "entry_000000000000000000000000000003ea"
    let e4 = "entry_000000000000000000000000000003eb"
    return [
      .object([
        "id": .string(e1),
        "task_id": .string(AppStoreDemoIDs.mtlsTask),
        "author_id": .string(AppStoreDemoIDs.atlas),
        "kind": .string("worklog"),
        "body": .string(
          "Staged dual-pin Ed25519 + RSA-SHA2 host keys on `us-west-2b` and ran 48 automated reconnect cases across active observer subscriptions."
        ),
        "generation": .integer(1),
        "revision": .integer(1),
        "mentions": .array([]),
        "created_at": .integer(now - 2_400),
        "updated_at": .integer(now - 2_400),
      ]),
      .object([
        "id": .string(e2),
        "task_id": .string(AppStoreDemoIDs.mtlsTask),
        "author_id": .string(AppStoreDemoIDs.elena),
        "kind": .string("comment"),
        "body": .string(
          "Did we verify that unpinned leaf certificates fail closed before inner mTLS stream negotiation?"
        ),
        "generation": .integer(1),
        "revision": .integer(1),
        "mentions": .array([.string(AppStoreDemoIDs.atlas)]),
        "created_at": .integer(now - 1_500),
        "updated_at": .integer(now - 1_500),
      ]),
      .object([
        "id": .string(e3),
        "task_id": .string(AppStoreDemoIDs.mtlsTask),
        "author_id": .string(AppStoreDemoIDs.atlas),
        "parent_id": .string(e2),
        "kind": .string("comment"),
        "body": .string(
          "Confirmed — `TestRejectUnpinnedLeafBeforeMTLS` rejects mismatched host keys in 1.4 ms with `transport-pin-mismatch` before opening the inner TLS channel."
        ),
        "generation": .integer(1),
        "revision": .integer(1),
        "mentions": .array([.string(AppStoreDemoIDs.elena)]),
        "created_at": .integer(now - 1_100),
        "updated_at": .integer(now - 1_100),
      ]),
      .object([
        "id": .string(e4),
        "task_id": .string(AppStoreDemoIDs.mtlsTask),
        "author_id": .string(AppStoreDemoIDs.sable),
        "kind": .string("worklog"),
        "body": .string(
          "Independent verification check in progress: replaying pin rotation trace against `eu-central-1` staging relay."
        ),
        "generation": .integer(1),
        "revision": .integer(1),
        "mentions": .array([.string(AppStoreDemoIDs.elena)]),
        "created_at": .integer(now - 360),
        "updated_at": .integer(now - 360),
      ]),
    ]
  }

  static func sampleRuns(now: Int64) -> [JSONValue] {
    [
      .object([
        "id": .string(AppStoreDemoIDs.mtlsRun),
        "task_id": .string(AppStoreDemoIDs.mtlsTask),
        "kind": .string("execution"),
        "state": .string("completed"),
        "agent_id": .string(AppStoreDemoIDs.atlas),
        "provider": .string("copilot"),
        "attempt": .integer(2),
        "summary": .string(
          "48/48 dual-pin SSH + mTLS rotation tests passed; 0 dropped observer streams"),
        "evidence": .array([
          .string("go test ./internal/transport/... -count=1 (14.2s, 48 passed)"),
          .string("Canary rollover generation 11 -> 12 verified with p99 handshake 18 ms"),
        ]),
        "started_at": .integer(now - 1_020),
        "finished_at": .integer(now - 480),
      ]),
      .object([
        "id": .string(AppStoreDemoIDs.mtlsPreviousRun),
        "task_id": .string(AppStoreDemoIDs.mtlsTask),
        "kind": .string("verification"),
        "state": .string("running"),
        "agent_id": .string(AppStoreDemoIDs.sable),
        "provider": .string("codex"),
        "attempt": .integer(1),
        "summary": .string("Independent verification pass on eu-central-1 staging relay"),
        "evidence": .array([.string("Replaying 3-stage leaf rotation sequence")]),
        "started_at": .integer(now - 300),
        "finished_at": .integer(0),
      ]),
    ]
  }

  static func sampleMentions(now: Int64) -> [JSONValue] {
    [
      .object([
        "id": .string("entry_000000000000000000000000000003ea"),
        "entry_id": .string("entry_000000000000000000000000000003ea"),
        "title": .string("Atlas replied on mTLS host-certificate pin rotation"),
        "created_at": .integer(now - 1_100),
      ]),
      .object([
        "id": .string("entry_000000000000000000000000000003eb"),
        "entry_id": .string("entry_000000000000000000000000000003eb"),
        "title": .string("Sable started independent verification on eu-central-1"),
        "created_at": .integer(now - 360),
      ]),
    ]
  }

  static func sampleNote(scope: String, target: String, now: Int64) -> JSONValue {
    let body: String
    if scope == "project" {
      body = """
        # Core Infrastructure Runbook

        All edge relays enforce **pinned Ed25519 + RSA-SHA2 SSH** wrapping **inner mutual TLS** with independent per-device keys.

        ## Active Release Gates (`v0.4.0`)

        - Stage next-epoch host keys 24 hours prior to cutover.
        - Require independent verification by a second registered agent before closing transport tasks.
        - Keep private device keys hardware-bound; export only signed public enrollment requests.
        """
    } else {
      body = """
        # v0.4.0 Engineering & Release Handbook

        Coordinate autonomous build, security, and mobile agents from one verified source of truth while keeping irreversible operations gated behind explicit Founder approval.

        ## Release Checklist

        - **Transport & Identity** — Verify dual-pin mTLS rollover across `us-west-2` and `eu-central-1` (@\(AppStoreDemoIDs.mtlsTask)).
        - **Edge Inference** — Publish `Qwen 3.8 27B` `q8_0` and `q4_K_M` throughput baselines on 64 GB workers (@\(AppStoreDemoIDs.kestrel)).
        - **Mobile & Desktop** — Confirm background turn continuity, atomic draft flushes, and 256 KiB verified file transfers (@\(AppStoreDemoIDs.meridian)).

        ## Operating Principles

        - Non-destructive reads and reversible edits run seamlessly; destructive resets, deletes, and restarts require explicit Founder confirmation.
        - Every task completion requires independent verification by a distinct actor.
        """
    }
    return .object([
      "id": .string(scope == "company" ? "note_company" : "note_" + target),
      "scope": .string(scope),
      "target_id": .string(target),
      "revision": .integer(14),
      "content": .string(body),
      "updated_by": .string(AppStoreDemoIDs.elena),
      "updated_at": .integer(now - 1_260),
    ])
  }

  static func sampleUsageEvents(now: Int64) -> [JSONValue] {
    func ev(
      id: String, agent: String, task: String, phase: String, provider: String, model: String,
      invocations: Int64, input: Int64, cached: Int64, output: Int64, reasoning: Int64 = 0,
      micro: Int64, ago: Int64
    ) -> JSONValue {
      .object([
        "id": .string(id),
        "agent_id": .string(agent),
        "invocation_id": .string("inv_" + id),
        "task_id": .string(task),
        "phase": .string(phase),
        "provider": .string(provider),
        "model": .string(model),
        "outcome": .string("completed"),
        "credit_source": .string("provider"),
        "token_source": .string("provider"),
        "invocations": .integer(invocations),
        "input_tokens": .integer(input),
        "cached_input_tokens": .integer(cached),
        "cache_write_tokens": .integer(0),
        "output_tokens": .integer(output),
        "reasoning_tokens": .integer(reasoning),
        "total_tokens": .integer(input + output),
        "micro_credits": .integer(micro),
        "credits": .string(CreditUsageTotalsRecord.formatMicroCredits(micro)),
        "recorded_at": .integer(now - ago),
      ])
    }

    return [
      ev(
        id: "usage_demo_01", agent: AppStoreDemoIDs.atlas, task: AppStoreDemoIDs.mtlsTask,
        phase: "execution", provider: "copilot", model: "claude-sonnet-4.5",
        invocations: 24, input: 780_000, cached: 490_000, output: 94_000, reasoning: 18_000,
        micro: 28_400_000, ago: 540),
      ev(
        id: "usage_demo_02", agent: AppStoreDemoIDs.meridian, task: AppStoreDemoIDs.usageCacheTask,
        phase: "execution", provider: "gemini", model: "gemini-2.5-pro",
        invocations: 19, input: 560_000, cached: 310_000, output: 85_200, reasoning: 22_000,
        micro: 26_500_000, ago: 1_900),
      ev(
        id: "usage_demo_03", agent: AppStoreDemoIDs.elena, task: AppStoreDemoIDs.keepaliveTask,
        phase: "chat", provider: "gemini", model: "gemini-2.5-pro",
        invocations: 8, input: 210_000, cached: 130_000, output: 32_800, reasoning: 8_000,
        micro: 6_200_000, ago: 2_800),
      ev(
        id: "usage_demo_04", agent: AppStoreDemoIDs.sable, task: AppStoreDemoIDs.relayTelemetryTask,
        phase: "verification", provider: "codex", model: "gpt-5.3-codex",
        invocations: 16, input: 410_000, cached: 220_000, output: 54_000, reasoning: 24_000,
        micro: 21_000_000, ago: 6_400),
      ev(
        id: "usage_demo_05", agent: AppStoreDemoIDs.atlas,
        task: AppStoreDemoIDs.fileTransferTask,
        phase: "execution", provider: "copilot", model: "claude-sonnet-4.5",
        invocations: 14, input: 360_000, cached: 210_000, output: 46_000,
        micro: 14_200_000, ago: 21_600),
      ev(
        id: "usage_demo_06", agent: AppStoreDemoIDs.elena, task: AppStoreDemoIDs.mtlsTask,
        phase: "review", provider: "copilot", model: "claude-sonnet-4.5",
        invocations: 6, input: 152_000, cached: 95_000, output: 18_000,
        micro: 12_200_000, ago: 38_000),
      ev(
        id: "usage_demo_07", agent: AppStoreDemoIDs.kestrel, task: AppStoreDemoIDs.qwenBenchTask,
        phase: "execution", provider: "local", model: "qwen3.8:27b-q8_0",
        invocations: 8, input: 420_000, cached: 260_000, output: 64_000,
        micro: 0, ago: 4_200),
    ]
  }

  static func sampleEnvironment(agentID: String, now: Int64) -> JSONValue {
    let isLinux = agentID == AppStoreDemoIDs.kestrel || agentID == AppStoreDemoIDs.sable
    let hostName =
      agentID == AppStoreDemoIDs.kestrel
      ? "gpu-node-ubuntu-02"
      : agentID == AppStoreDemoIDs.meridian
        ? "mac-mini-qa-03"
        : agentID == AppStoreDemoIDs.sable ? "sec-audit-linux-04" : "mac-studio-build-01"
    return .object([
      "agent_id": .string(agentID),
      "server_observed_at": .integer(now - 4),
      "computers": .array([
        .object([
          "binding_id": .string(agentID),
          "device_name": .string(hostName),
          "generation": .integer(3),
          "received_at": .integer(now - 6),
          "stale": .bool(false),
          "observation": .object([
            "version": .integer(1),
            "observed_at": .integer(now - 7),
            "system": .object([
              "os": .string(isLinux ? "linux" : "darwin"),
              "os_version": .string(isLinux ? "Ubuntu 24.04.2 LTS" : "macOS 15.4"),
              "kernel": .string(isLinux ? "6.8.0-52-generic" : "Darwin 24.4.0"),
              "architecture": .string("arm64"),
              "go_version": .string("go1.27.1"),
            ]),
            "cpu": .object([
              "model": .string(isLinux ? "AMD EPYC 9354P" : "Apple M4 Ultra"),
              "logical_cores": .integer(isLinux ? 32 : 28),
              "physical_cores": .integer(isLinux ? 32 : 28),
            ]),
            "memory": .object([
              "total_bytes": .integer(137_438_953_472),
              "available_bytes": .integer(90_194_313_216),
              "free_bytes": .integer(64_424_509_440),
            ]),
            "disk": .object([
              "total_bytes": .integer(2_199_023_255_552),
              "available_bytes": .integer(1_429_365_116_108),
            ]),
            "executables": .array(
              ["agent-cli", "agent-service", "agent-identity"].map { name in
                .object([
                  "name": .string(name),
                  "state": .string("observed"),
                  "version": .string("0.3.80"),
                  "running_version": .string("0.3.80"),
                  "commit": .string("94e2c1a8"),
                  "running": .bool(name != "agent-cli"),
                ])
              }),
            "problems": .array([]),
          ]),
        ])
      ]),
    ])
  }

  static func sampleDiagnostics(agent: JSONValue, now: Int64) -> JSONValue {
    let id = agent.id ?? AppStoreDemoIDs.atlas
    let mode = agent["mode"]?.string ?? "ai"
    let prefProv = agent["preferences"]?["provider"]?.string ?? "copilot"
    let prefModel = agent["preferences"]?["model"]?.string ?? "claude-sonnet-4.5"
    return .object([
      "agent_id": .string(id),
      "name": agent["name"] ?? .string("Atlas"),
      "mode": .string(mode),
      "state": .string("healthy"),
      "stale": .bool(false),
      "observed_at": .integer(now - 5),
      "last_seen": .integer(now - 8),
      "received_at": .integer(now - 6),
      "pending_replies": .integer(0),
      "reason": .string("Executing dual-pin TLS transport verification (step 4 of 5)"),
      "next_action": .string("Await independent verification from Sable before closing task"),
      "health": .object([
        "version": .integer(1),
        "phase": .string("executing"),
        "activity": .string("go test ./internal/transport/... -run TestDualPinRollover"),
        "mode": .string(mode),
        "provider": .string(prefProv),
        "preferred_provider": .string(prefProv),
        "model": .string(prefModel),
        "provider_version": .string("1.14.2"),
        "authentication": .string("authenticated"),
        "blocker": .string("None"),
        "pending_reports": .integer(0),
        "task_id": .string(AppStoreDemoIDs.mtlsTask),
        "observed_at": .integer(now - 6),
        "authentication_observed_at": .integer(now - 45),
        "phase_started_at": .integer(now - 480),
        "deadline_at": .integer(now + 1_320),
        "step_started_at": .integer(now - 95),
        "step_finished_at": .integer(now - 12),
        "last_progress_at": .integer(now - 12),
        "last_action_at": .integer(now - 12),
        "problems": .array([]),
      ]),
    ])
  }
}
