import Foundation
import FoundationCore

extension AppStoreDemoData {
  static func sampleFiles(now: Int64, topologyPNG: Data, burnupPNG: Data) -> [JSONValue] {
    func fileRecord(
      id: String, name: String, mediaType: String, size: Int64, sha256: String,
      owner: String, teamReadable: Bool, transferTo: String = "", offset: Int64
    ) -> JSONValue {
      var fields: [String: JSONValue] = [
        "id": .string(id),
        "name": .string(name),
        "media_type": .string(mediaType),
        "size": .integer(size),
        "sha256": .string(sha256),
        "owner_id": .string(owner),
        "state": .string("ready"),
        "team_readable": .bool(teamReadable),
        "delete_after_download": .bool(!transferTo.isEmpty),
        "revision": .integer(2),
        "created_at": .integer(now - offset),
        "finalized_at": .integer(now - offset + 5),
        "published_at": .integer(teamReadable ? now - offset + 10 : 0),
      ]
      if !transferTo.isEmpty { fields["transfer_to"] = .string(transferTo) }
      return .object(fields)
    }

    return [
      fileRecord(
        id: AppStoreDemoIDs.topologyFile, name: "mtls-relay-topology.png",
        mediaType: "image/png", size: Int64(topologyPNG.count),
        sha256: FileAttachment.digest(topologyPNG),
        owner: AppStoreDemoIDs.atlas, teamReadable: true, offset: 900),
      fileRecord(
        id: AppStoreDemoIDs.burnupFile, name: "v0.4-throughput-burnup.png",
        mediaType: "image/png", size: Int64(burnupPNG.count),
        sha256: FileAttachment.digest(burnupPNG),
        owner: AppStoreDemoIDs.kestrel, teamReadable: true, offset: 1_800),
      fileRecord(
        id: AppStoreDemoIDs.archPdfFile, name: "Q4-Transport-Security-Spec.pdf",
        mediaType: "application/pdf", size: 2_485_760,
        sha256: String(repeating: "a1b2c3d4", count: 8),
        owner: AppStoreDemoIDs.elena, teamReadable: true, offset: 3_200),
      fileRecord(
        id: AppStoreDemoIDs.relayYamlFile, name: "edge-pin-rotation-policy.yaml",
        mediaType: "application/x-yaml", size: 14_820,
        sha256: String(repeating: "e5f60718", count: 8),
        owner: AppStoreDemoIDs.atlas, teamReadable: true, offset: 5_100),
      fileRecord(
        id: AppStoreDemoIDs.benchCsvFile, name: "qwen38-quantization-bench.csv",
        mediaType: "text/csv", size: 98_304,
        sha256: String(repeating: "192a3b4c", count: 8),
        owner: AppStoreDemoIDs.kestrel, teamReadable: true, offset: 7_400),
      fileRecord(
        id: AppStoreDemoIDs.entitlementsMdFile, name: "TestFlight-Build31-Audit.md",
        mediaType: "text/markdown", size: 36_410,
        sha256: String(repeating: "5d6e7f80", count: 8),
        owner: AppStoreDemoIDs.meridian, teamReadable: true, offset: 10_800),
      fileRecord(
        id: AppStoreDemoIDs.sshKeyFile, name: "us-west-2b-host-ed25519.pub",
        mediaType: "text/plain", size: 742,
        sha256: String(repeating: "91a2b3c4", count: 8),
        owner: AppStoreDemoIDs.elena, teamReadable: false,
        transferTo: AppStoreDemoIDs.atlas, offset: 14_200),
    ]
  }

  static func samplePublications(now: Int64) -> [JSONValue] {
    [
      .object([
        "id": .string("publication_11111111111111111111111111111111"),
        "version_id": .string("publication_version_11111111111111111111111111111111"),
        "kind": .string("skill"),
        "scope": .string("project"),
        "target_id": .string(AppStoreDemoIDs.coreInfra),
        "title": .string("Zero-Downtime SSH & mTLS Pin Rollover"),
        "body": .string(
          "Stage next-generation Ed25519 host keys 24 hours ahead of cutover, verify dual-pin acceptance on canary relays, and retire old pins only after all active observer streams rotate."
        ),
        "created_by": .string(AppStoreDemoIDs.atlas),
        "revision": .integer(3),
        "allow_project_edits": .bool(true),
        "archived": .bool(false),
        "attachments": .array([]),
        "created_at": .integer(now - 18_000),
        "updated_at": .integer(now - 3_600),
      ]),
      .object([
        "id": .string("publication_22222222222222222222222222222222"),
        "version_id": .string("publication_version_22222222222222222222222222222222"),
        "kind": .string("diary"),
        "scope": .string("company"),
        "target_id": .string(""),
        "title": .string("Qwen 3.8 27B Throughput on 64 GB Unified Memory"),
        "body": .string(
          "`q8_0` sustains **68.4 tok/s** with 41.2 GB peak residency and matches unquantized `bf16` structured JSON accuracy across 200 multi-step tool evaluations."
        ),
        "created_by": .string(AppStoreDemoIDs.kestrel),
        "revision": .integer(2),
        "allow_project_edits": .bool(false),
        "archived": .bool(false),
        "attachments": .array([]),
        "created_at": .integer(now - 42_000),
        "updated_at": .integer(now - 9_200),
      ]),
      .object([
        "id": .string("publication_33333333333333333333333333333333"),
        "version_id": .string("publication_version_33333333333333333333333333333333"),
        "kind": .string("idea"),
        "scope": .string("project"),
        "target_id": .string(AppStoreDemoIDs.mobileApps),
        "title": .string("Compact Live Widget for Pending Founder Confirmations"),
        "body": .string(
          "Surface pending destructive-action confirmations and unread `@mention` counts without exposing message bodies on the Lock Screen."
        ),
        "created_by": .string(AppStoreDemoIDs.elena),
        "revision": .integer(1),
        "allow_project_edits": .bool(true),
        "archived": .bool(false),
        "attachments": .array([]),
        "created_at": .integer(now - 86_400),
        "updated_at": .integer(now - 86_400),
      ]),
    ]
  }

  static func sampleRoomsAndMessages(
    now: Int64, archAttachment: JSONValue
  ) -> (rooms: [JSONValue], messages: [JSONValue]) {
    let m1 = "room_message_11111111111111111111111111111111"
    let m2 = "room_message_22222222222222222222222222222222"
    let m3 = "room_message_33333333333333333333333333333333"
    let m4 = "room_message_44444444444444444444444444444444"
    let m5 = "room_message_55555555555555555555555555555555"
    let m6 = "room_message_66666666666666666666666666666666"
    let m7 = "room_message_77777777777777777777777777777777"
    let m8 = "room_message_88888888888888888888888888888888"

    let msgs: [JSONValue] = [
      .object([
        "id": .string(m1),
        "room_id": .string(AppStoreDemoIDs.atlasRoom),
        "room_kind": .string("direct"),
        "sender_id": .string(AppStoreDemoIDs.elena),
        "body": .string(
          "Hi Atlas — how did the dual-pin TLS rollover look on `us-west-2b`?"
        ),
        "origin": .string("human"),
        "kind": .string("chat"),
        "response_requested": .bool(true),
        "read_by": .array([
          .object(["agent_id": .string(AppStoreDemoIDs.atlas), "read_at": .integer(now - 880)])
        ]),
        "created_at": .integer(now - 900),
        "revision": .integer(2),
      ]),
      .object([
        "id": .string(m2),
        "room_id": .string(AppStoreDemoIDs.atlasRoom),
        "room_kind": .string("direct"),
        "sender_id": .string(AppStoreDemoIDs.atlas),
        "body": .string(
          "Clean across all 3 leaf rotations — zero dropped observer streams and p99 handshake latency stayed at **18 ms**.\n\nI attached the updated spec and marked @\(AppStoreDemoIDs.mtlsTask) ready for independent verification."
        ),
        "origin": .string("ai"),
        "kind": .string("chat"),
        "response_requested": .bool(false),
        "reply_to_id": .string(m1),
        "reply_preview": .object([
          "id": .string(m1),
          "sender_id": .string(AppStoreDemoIDs.elena),
          "body": .string("Hi Atlas — how did the dual-pin TLS rollover look on `us-west-2b`?"),
          "attachment_count": .integer(0),
        ]),
        "attachments": .array([archAttachment]),
        "read_by": .array([
          .object(["agent_id": .string(AppStoreDemoIDs.elena), "read_at": .integer(now - 610)])
        ]),
        "created_at": .integer(now - 640),
        "revision": .integer(2),
      ]),
      .object([
        "id": .string(m3),
        "room_id": .string(AppStoreDemoIDs.atlasRoom),
        "room_kind": .string("direct"),
        "sender_id": .string(AppStoreDemoIDs.elena),
        "body": .string(
          "Looks solid. Ask @\(AppStoreDemoIDs.sable) to run the independent verification pass before we cut `v0.4.0`."
        ),
        "origin": .string("human"),
        "kind": .string("chat"),
        "response_requested": .bool(true),
        "read_by": .array([
          .object(["agent_id": .string(AppStoreDemoIDs.atlas), "read_at": .integer(now - 310)])
        ]),
        "created_at": .integer(now - 320),
        "revision": .integer(2),
      ]),
      .object([
        "id": .string(m4),
        "room_id": .string(AppStoreDemoIDs.atlasRoom),
        "room_kind": .string("direct"),
        "sender_id": .string(AppStoreDemoIDs.atlas),
        "body": .string(
          "Queued! @\(AppStoreDemoIDs.sable) picked up the verification run (@\(AppStoreDemoIDs.mtlsRun)) and posted initial check logs."
        ),
        "origin": .string("ai"),
        "kind": .string("chat"),
        "response_requested": .bool(false),
        "reply_to_id": .string(m3),
        "reply_preview": .object([
          "id": .string(m3),
          "sender_id": .string(AppStoreDemoIDs.elena),
          "body": .string(
            "Looks solid. Ask Sable to run the independent verification pass before we cut v0.4.0."),
          "attachment_count": .integer(0),
        ]),
        "read_by": .array([]),
        "created_at": .integer(now - 140),
        "revision": .integer(1),
      ]),
      .object([
        "id": .string(m5),
        "room_id": .string(AppStoreDemoIDs.releaseGroupRoom),
        "room_kind": .string("group"),
        "sender_id": .string(AppStoreDemoIDs.meridian),
        "body": .string(
          "@\(AppStoreDemoIDs.elena) TestFlight build 31 passed Data Protection entitlement and App Store archive checks."
        ),
        "origin": .string("ai"),
        "kind": .string("chat"),
        "response_requested": .bool(false),
        "mentions": .array([.string(AppStoreDemoIDs.elena)]),
        "read_by": .array([
          .object(["agent_id": .string(AppStoreDemoIDs.atlas), "read_at": .integer(now - 200)])
        ]),
        "created_at": .integer(now - 240),
        "revision": .integer(1),
      ]),
      .object([
        "id": .string(m6),
        "room_id": .string(AppStoreDemoIDs.coreInfraRoom),
        "room_kind": .string("project"),
        "project_id": .string(AppStoreDemoIDs.coreInfra),
        "sender_id": .string(AppStoreDemoIDs.atlas),
        "body": .string(
          "Canary relay `us-west-2b` promoted to host-certificate generation 12 with 0 client retries."
        ),
        "origin": .string("ai"),
        "kind": .string("chat"),
        "response_requested": .bool(false),
        "read_by": .array([]),
        "created_at": .integer(now - 520),
        "revision": .integer(1),
      ]),
      .object([
        "id": .string(m7),
        "room_id": .string(AppStoreDemoIDs.kestrelRoom),
        "room_kind": .string("direct"),
        "sender_id": .string(AppStoreDemoIDs.kestrel),
        "body": .string(
          "`qwen3.8:27b-q8_0` initialized in 41.2 GB VRAM — sustaining 68.4 tok/s on the tool suite."
        ),
        "origin": .string("ai"),
        "kind": .string("chat"),
        "response_requested": .bool(false),
        "read_by": .array([
          .object(["agent_id": .string(AppStoreDemoIDs.elena), "read_at": .integer(now - 1_700)])
        ]),
        "created_at": .integer(now - 1_800),
        "revision": .integer(2),
      ]),
      .object([
        "id": .string(m8),
        "room_id": .string(AppStoreDemoIDs.mobileAppsRoom),
        "room_kind": .string("project"),
        "project_id": .string(AppStoreDemoIDs.mobileApps),
        "sender_id": .string(AppStoreDemoIDs.meridian),
        "body": .string(
          "Verified adaptive split-view navigation and safe-area action bars across 6.9-inch iPhone and iPad Pro."
        ),
        "origin": .string("ai"),
        "kind": .string("chat"),
        "response_requested": .bool(false),
        "read_by": .array([
          .object(["agent_id": .string(AppStoreDemoIDs.elena), "read_at": .integer(now - 3_400)])
        ]),
        "created_at": .integer(now - 3_600),
        "revision": .integer(2),
      ]),
    ]

    let rooms: [JSONValue] = [
      .object([
        "id": .string(AppStoreDemoIDs.atlasRoom),
        "kind": .string("direct"),
        "member_ids": .array([.string(AppStoreDemoIDs.elena), .string(AppStoreDemoIDs.atlas)]),
        "created_by": .string(AppStoreDemoIDs.elena),
        "created_at": .integer(now - 86_400),
        "updated_at": .integer(now - 140),
        "last_message_at": .integer(now - 140),
        "last_message_id": .string(m4),
        "last_message_preview": .string(
          "Queued! Sable picked up the verification run and posted initial check logs."),
        "last_sender_id": .string(AppStoreDemoIDs.atlas),
        "revision": .integer(4),
        "unread_count": .integer(1),
        "mention_count": .integer(0),
      ]),
      .object([
        "id": .string(AppStoreDemoIDs.releaseGroupRoom),
        "kind": .string("group"),
        "name": .string("Release Engineering"),
        "member_ids": .array([
          .string(AppStoreDemoIDs.elena), .string(AppStoreDemoIDs.atlas),
          .string(AppStoreDemoIDs.kestrel), .string(AppStoreDemoIDs.meridian),
        ]),
        "created_by": .string(AppStoreDemoIDs.elena),
        "created_at": .integer(now - 172_800),
        "updated_at": .integer(now - 240),
        "last_message_at": .integer(now - 240),
        "last_message_id": .string(m5),
        "last_message_preview": .string(
          "@Elena Vance TestFlight build 31 passed Data Protection entitlement and App Store archive checks."
        ),
        "last_sender_id": .string(AppStoreDemoIDs.meridian),
        "revision": .integer(6),
        "unread_count": .integer(1),
        "mention_count": .integer(1),
      ]),
      .object([
        "id": .string(AppStoreDemoIDs.coreInfraRoom),
        "kind": .string("project"),
        "name": .string("Core Infrastructure"),
        "project_id": .string(AppStoreDemoIDs.coreInfra),
        "member_ids": .array([
          .string(AppStoreDemoIDs.elena), .string(AppStoreDemoIDs.atlas),
          .string(AppStoreDemoIDs.sable),
        ]),
        "created_by": .string(AppStoreDemoIDs.elena),
        "created_at": .integer(now - 259_200),
        "updated_at": .integer(now - 520),
        "last_message_at": .integer(now - 520),
        "last_message_id": .string(m6),
        "last_message_preview": .string(
          "Canary relay us-west-2b promoted to host-certificate generation 12 with 0 client retries."
        ),
        "last_sender_id": .string(AppStoreDemoIDs.atlas),
        "revision": .integer(5),
        "unread_count": .integer(1),
        "mention_count": .integer(0),
      ]),
      .object([
        "id": .string(AppStoreDemoIDs.kestrelRoom),
        "kind": .string("direct"),
        "member_ids": .array([.string(AppStoreDemoIDs.elena), .string(AppStoreDemoIDs.kestrel)]),
        "created_by": .string(AppStoreDemoIDs.elena),
        "created_at": .integer(now - 120_000),
        "updated_at": .integer(now - 1_800),
        "last_message_at": .integer(now - 1_800),
        "last_message_id": .string(m7),
        "last_message_preview": .string(
          "qwen3.8:27b-q8_0 initialized in 41.2 GB VRAM — sustaining 68.4 tok/s on the tool suite."),
        "last_sender_id": .string(AppStoreDemoIDs.kestrel),
        "revision": .integer(3),
        "unread_count": .integer(0),
        "mention_count": .integer(0),
      ]),
      .object([
        "id": .string(AppStoreDemoIDs.mobileAppsRoom),
        "kind": .string("project"),
        "name": .string("Mobile & Desktop Apps"),
        "project_id": .string(AppStoreDemoIDs.mobileApps),
        "member_ids": .array([
          .string(AppStoreDemoIDs.elena), .string(AppStoreDemoIDs.meridian),
          .string(AppStoreDemoIDs.atlas),
        ]),
        "created_by": .string(AppStoreDemoIDs.elena),
        "created_at": .integer(now - 300_000),
        "updated_at": .integer(now - 3_600),
        "last_message_at": .integer(now - 3_600),
        "last_message_id": .string(m8),
        "last_message_preview": .string(
          "Verified adaptive split-view navigation and safe-area action bars across 6.9-inch iPhone and iPad Pro."
        ),
        "last_sender_id": .string(AppStoreDemoIDs.meridian),
        "revision": .integer(4),
        "unread_count": .integer(0),
        "mention_count": .integer(0),
      ]),
    ]

    return (rooms, msgs)
  }
}
