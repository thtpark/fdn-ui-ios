import Foundation
import FoundationCore

extension AppStoreDemoData {
  static func sampleAgents(now: Int64) -> [JSONValue] {
    func item(
      id: String, name: String, founder: Bool, mode: String, provider: String, model: String,
      statusState: String, statusText: String
    ) -> JSONValue {
      .object([
        "id": .string(id),
        "name": .string(name),
        "founder": .bool(founder),
        "active": .bool(true),
        "mode": .string(mode),
        "revision": .integer(4),
        "last_seen": .integer(now - 8),
        "preferences": .object([
          "provider": .string(provider),
          "model": .string(model),
          "revision": .integer(2),
        ]),
        "status": .object([
          "state": .string(statusState),
          "text": .string(statusText),
          "stale": .bool(false),
        ]),
      ])
    }
    return [
      item(
        id: AppStoreDemoIDs.elena, name: "Elena Vance", founder: true, mode: "manual",
        provider: "gemini", model: "gemini-2.5-pro", statusState: "working",
        statusText: "Reviewing v0.4.0 release readiness"),
      item(
        id: AppStoreDemoIDs.atlas, name: "Atlas", founder: false, mode: "ai",
        provider: "copilot", model: "claude-sonnet-4.5", statusState: "working",
        statusText: "Running TLS pin rotation integration suite"),
      item(
        id: AppStoreDemoIDs.kestrel, name: "Kestrel", founder: false, mode: "ai",
        provider: "local", model: "qwen3.8:27b-q8_0", statusState: "idle",
        statusText: "Ready — 68 tok/s local Qwen 3.8 27B active"),
      item(
        id: AppStoreDemoIDs.meridian, name: "Meridian", founder: false, mode: "ai",
        provider: "antigravity", model: "gemini-2.5-pro", statusState: "working",
        statusText: "Verifying TestFlight archive & export entitlements"),
      item(
        id: AppStoreDemoIDs.sable, name: "Sable", founder: false, mode: "ai",
        provider: "codex", model: "gpt-5.3-codex", statusState: "idle",
        statusText: "Standing by for scheduled security sweep"),
    ]
  }

  static func sampleProjects() -> [JSONValue] {
    [
      .object([
        "id": .string(AppStoreDemoIDs.coreInfra),
        "name": .string("Core Infrastructure"),
        "description": .string(
          "Pinned SSH transport, mutual TLS host-certificate rotation, identity proxy policies, and zero-downtime rollouts."
        ),
        "owner_id": .string(AppStoreDemoIDs.elena),
        "delegates": .array([.string(AppStoreDemoIDs.atlas), .string(AppStoreDemoIDs.sable)]),
        "revision": .integer(6),
        "epoch": .integer(3),
        "archived": .bool(false),
      ]),
      .object([
        "id": .string(AppStoreDemoIDs.mobileApps),
        "name": .string("Mobile & Desktop Apps"),
        "description": .string(
          "Native SwiftUI Founder workspaces for iOS, iPadOS, and macOS with offline-resilient proposals and shared media."
        ),
        "owner_id": .string(AppStoreDemoIDs.elena),
        "delegates": .array([.string(AppStoreDemoIDs.meridian), .string(AppStoreDemoIDs.atlas)]),
        "revision": .integer(5),
        "epoch": .integer(2),
        "archived": .bool(false),
      ]),
      .object([
        "id": .string(AppStoreDemoIDs.edgeInference),
        "name": .string("Edge Inference"),
        "description": .string(
          "Managed on-device Qwen 3.8 27B quantization, unified memory scheduling, and authenticated model catalogs."
        ),
        "owner_id": .string(AppStoreDemoIDs.elena),
        "delegates": .array([.string(AppStoreDemoIDs.kestrel)]),
        "revision": .integer(4),
        "epoch": .integer(2),
        "archived": .bool(false),
      ]),
    ]
  }

  static func sampleTasks(now: Int64, archAttachment: JSONValue) -> [JSONValue] {
    func task(
      id: String, project: String, title: String, status: String, assignee: String,
      priority: TaskPriorityLevel, importance: Int64, provider: String, model: String,
      updatedOffset: Int64,
      description: String, criteria: String, summary: String? = nil, evidence: [String] = [],
      repetitive: Bool = false, attachments: [JSONValue] = []
    ) -> JSONValue {
      var fields: [String: JSONValue] = [
        "id": .string(id),
        "project_id": .string(project),
        "title": .string(title),
        "description": .string(description),
        "acceptance_criteria": .string(criteria),
        "status": .string(status),
        "assignee_id": .string(assignee),
        "provider": .string(provider),
        "model": .string(model),
        "workspace_ref": .string("fdn-core-main"),
        "repetitive": .bool(repetitive),
        "priority": .integer(Int64(priority.rawValue)),
        "importance": .integer(importance),
        "revision": .integer(9),
        "spec_generation": .integer(4),
        "result_generation": .integer(summary == nil ? 0 : 2),
        "discussion_generation": .integer(3),
        "attempts": .integer(1),
        "updated_at": .integer(now - updatedOffset),
        "attachments": .array(attachments),
        "policy": .object([
          "required_actors": .array([]),
          "independent_readiness": .bool(true),
          "independent_verification": .bool(true),
        ]),
        "retry_policy": .object(["max_retries": .integer(2), "backoff_seconds": .integer(60)]),
      ]
      if repetitive {
        fields["recurrence"] = .object([
          "cadence": .string("daily"),
          "interval": .integer(1),
          "timezone": .string("America/Los_Angeles"),
          "revision": .integer(2),
        ])
      }
      if let summary {
        fields["result"] = .object([
          "summary": .string(summary),
          "evidence": .array(evidence.map(JSONValue.string)),
        ])
      }
      return .object(fields)
    }

    return [
      task(
        id: AppStoreDemoIDs.mtlsTask, project: AppStoreDemoIDs.coreInfra,
        title: "Verify mTLS host-certificate pin rotation across edge proxies",
        status: "completed", assignee: AppStoreDemoIDs.atlas, priority: .p1, importance: 1,
        provider: "copilot", model: "claude-sonnet-4.5", updatedOffset: 420,
        description: """
          Validate dual-pin Ed25519 + RSA-SHA2 host key and inner mTLS leaf rotation across `us-west-2` and `eu-central-1` relays without dropping active observer streams or queued proposals.
          """,
        criteria: """
          - Dual-pin handshake succeeds for both primary and staged host certificates.
          - Expired or unpinned leaf certificates fail closed with `transport-pin-mismatch`.
          - Active mobile observer subscriptions reconnect cleanly with zero duplicate receipts.
          """,
        summary:
          "All 48 transport rotation integration checks passed on `mac-studio-build-01` with 0 dropped subscriptions across 3 consecutive CA leaf rollovers.",
        evidence: [
          "`go test ./internal/transport/... -count=1` — 48 passed in 14.2s",
          "Canary relay `us-west-2b` rotated from generation 11 -> 12 with 0 client disconnects.",
        ],
        attachments: [archAttachment]),
      task(
        id: AppStoreDemoIDs.keepaliveTask, project: AppStoreDemoIDs.mobileApps,
        title: "Audit background keepalive & draft persistence during cellular handoff",
        status: "in-progress", assignee: AppStoreDemoIDs.elena, priority: .p1, importance: 1,
        provider: "gemini", model: "gemini-2.5-pro", updatedOffset: 1_140,
        description:
          "Ensure active Founder AI turns and chunked uploads survive Wi-Fi to 5G transitions while flushing local editor drafts atomically.",
        criteria: """
          - Drafts flush before scene background completion.
          - Passive room read receipts pause while backgrounded and resume on foreground.
          """),
      task(
        id: AppStoreDemoIDs.nightlyAuditTask, project: AppStoreDemoIDs.coreInfra,
        title: "Nightly dependency & reproducible binary digest sweep",
        status: "todo", assignee: AppStoreDemoIDs.elena, priority: .p2, importance: 2,
        provider: "codex", model: "gpt-5.3-codex", updatedOffset: 2_700,
        description:
          "Verify Go module checksums, XCFramework slice digests, and vulnerability advisories across `fdn` and client repositories.",
        criteria:
          "- Zero unpinned transitive dependencies.\n- Matching `FoundationRuntime.source.json` SHA-256 digest.",
        repetitive: true),
      task(
        id: AppStoreDemoIDs.qwenBenchTask, project: AppStoreDemoIDs.edgeInference,
        title: "Benchmark Qwen 3.8 27B q8_0 vs q4_K_M throughput on 64 GB nodes",
        status: "in-progress", assignee: AppStoreDemoIDs.kestrel, priority: .p1, importance: 1,
        provider: "local", model: "qwen3.8:27b-q8_0", updatedOffset: 1_920,
        description:
          "Compare sustained generation speed, KV-cache footprint, and structured JSON tool accuracy across quantization profiles.",
        criteria:
          "- Record p50/p95 tokens/sec and peak VRAM.\n- Publish results CSV to shared files."),
      task(
        id: AppStoreDemoIDs.usageCacheTask, project: AppStoreDemoIDs.mobileApps,
        title: "Add per-provider prompt cache hit breakdown to Credit Usage Explorer",
        status: "completed", assignee: AppStoreDemoIDs.meridian, priority: .p2, importance: 2,
        provider: "antigravity", model: "gemini-2.5-pro", updatedOffset: 3_600,
        description:
          "Surface cached input tokens alongside total tokens in Founder date-range usage queries and per-agent cards.",
        criteria:
          "- Totals match server ledger micro-credits.\n- Counter resets preserve historical period queries.",
        summary: "Implemented cached token breakdowns across iPhone, iPad, and macOS usage cards."),
      task(
        id: AppStoreDemoIDs.relayTelemetryTask, project: AppStoreDemoIDs.coreInfra,
        title: "Publish structured clock-skew alerts in per-agent diagnostics",
        status: "todo", assignee: AppStoreDemoIDs.sable, priority: .p2, importance: 2,
        provider: "codex", model: "gpt-5.3-codex", updatedOffset: 5_400,
        description:
          "Flag target computer clock drift exceeding 5 seconds separately from heartbeat staleness.",
        criteria: "- Distinct diagnostic code `target-clock-skew`.\n- Covered by unit tests."),
      task(
        id: AppStoreDemoIDs.fileTransferTask, project: AppStoreDemoIDs.mobileApps,
        title: "Ship chunked 256 KiB SHA-256 verified file transfers",
        status: "done", assignee: AppStoreDemoIDs.atlas, priority: .p1, importance: 1,
        provider: "copilot", model: "claude-sonnet-4.5", updatedOffset: 14_400,
        description:
          "Stream private 256 KiB chunks through the authenticated proxy with resumable journals and verified download receipts.",
        criteria: "- 1 GiB upper bound enforced.\n-Interrupted transfers resume exact byte offset.",
        summary: "Verified and merged in v0.3.80."),
      task(
        id: AppStoreDemoIDs.yubikeyTask, project: AppStoreDemoIDs.coreInfra,
        title: "Hardware security key attestation for secondary Founder tablets",
        status: "backlogged", assignee: AppStoreDemoIDs.sable, priority: .p3, importance: 3,
        provider: "codex", model: "gpt-5.3-codex", updatedOffset: 28_800,
        description:
          "Allow FIDO2 hardware key co-signing when enrolling additional Founder iPad devices.",
        criteria: "- Public attestation envelope verified offline before profile export."),
      task(
        id: AppStoreDemoIDs.offlineSearchTask, project: AppStoreDemoIDs.edgeInference,
        title: "Evaluate quantized q4_K_M fallback for 32 GB MacBook Pro workers",
        status: "backlogged", assignee: AppStoreDemoIDs.kestrel, priority: .p2, importance: 2,
        provider: "local", model: "qwen3.8:27b-q8_0", updatedOffset: 36_000,
        description:
          "Auto-select `q4_K_M` during `local-model-init` when unified memory is under 48 GB.",
        criteria: "- Memory headroom stays above 8 GB under 16k context load."),
    ]
  }
}
