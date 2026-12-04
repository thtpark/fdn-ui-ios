import CoreGraphics
import Foundation
import FoundationCore
import ImageIO
import UniformTypeIdentifiers

public enum AppStoreDemoIDs {
  public static let elena = "agent_11111111111111111111111111111111"
  public static let atlas = "agent_22222222222222222222222222222222"
  public static let kestrel = "agent_33333333333333333333333333333333"
  public static let meridian = "agent_44444444444444444444444444444444"
  public static let sable = "agent_55555555555555555555555555555555"

  public static let coreInfra = "project_44444444444444444444444444444444"
  public static let mobileApps = "project_88888888888888888888888888888888"
  public static let edgeInference = "project_99999999999999999999999999999999"

  public static let mtlsTask = "task_55555555555555555555555555555555"
  public static let qwenBenchTask = "task_66666666666666666666666666666666"
  public static let keepaliveTask = "task_77777777777777777777777777777777"
  public static let nightlyAuditTask = "task_88888888888888888888888888888888"
  public static let usageCacheTask = "task_99999999999999999999999999999999"
  public static let fileTransferTask = "task_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  public static let yubikeyTask = "task_bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  public static let relayTelemetryTask = "task_cccccccccccccccccccccccccccccccc"
  public static let offlineSearchTask = "task_dddddddddddddddddddddddddddddddd"

  public static let mtlsRun = "run_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  public static let mtlsPreviousRun = "run_bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

  public static let atlasRoom = RoomRecord.directRoomID(elena, atlas)
  public static let kestrelRoom = RoomRecord.directRoomID(elena, kestrel)
  public static let releaseGroupRoom = "room_cccccccccccccccccccccccccccccccc"
  public static let coreInfraRoom = RoomRecord.projectRoomID(coreInfra)
  public static let mobileAppsRoom = RoomRecord.projectRoomID(mobileApps)

  public static let topologyFile = "file_11111111111111111111111111111111"
  public static let burnupFile = "file_22222222222222222222222222222222"
  public static let archPdfFile = "file_33333333333333333333333333333333"
  public static let relayYamlFile = "file_44444444444444444444444444444444"
  public static let entitlementsMdFile = "file_55555555555555555555555555555555"
  public static let benchCsvFile = "file_66666666666666666666666666666666"
  public static let sshKeyFile = "file_77777777777777777777777777777777"

  public static let deviceID = "device_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  public static let instanceID = "foundation_us_west_prod"
  public static let mainChatID = "chat_11111111111111111111111111111111"
  public static let confirmChatID = "chat_22222222222222222222222222222222"
}

enum AppStoreDemoData {
  static var credentialConfigs: [MobileChatProviderConfig] {
    [
      MobileChatProviderConfig(
        providerID: "gemini", apiKey: "demo-keychain-gemini",
        customModel: "gemini-2.5-pro",
        discoveredModels: ["gemini-2.5-pro", "gemini-2.5-flash", "gemini-4-carbon"]),
      MobileChatProviderConfig(
        providerID: "anthropic", apiKey: "demo-keychain-anthropic",
        customModel: "claude-sonnet-4.5",
        discoveredModels: ["claude-sonnet-4.5", "claude-opus-4.5"]),
      MobileChatProviderConfig(
        providerID: "openai", apiKey: "demo-keychain-openai",
        customModel: "gpt-5.3-codex",
        discoveredModels: ["gpt-5.3-codex", "gpt-5.4"]),
    ]
  }

  static func identityJSON() -> JSONValue {
    .object([
      "agent_id": .string(AppStoreDemoIDs.elena),
      "device_id": .string(AppStoreDemoIDs.deviceID),
      "device_name": .string("Elena's iPhone Pro"),
      "instance_id": .string(AppStoreDemoIDs.instanceID),
      "generation": .integer(3),
      "owner_generation": .integer(3),
      "state": .string("active"),
      "assurance": .string("Pinned Ed25519 SSH + mTLS hardware-backed identity"),
    ])
  }

  static func seedStore(_ store: PrivateStore, settings: ConnectionSettings, now: Int64)
    async throws
  {
    let binding = try IdentityBinding(identityJSON())
    let mainTurns: [ChatTurn] = [
      ChatTurn(
        id: "turn_11111111111111111111111111111111",
        userPrompt:
          "Summarize tasks awaiting verification, check cluster health, and flag any blockers before we cut v0.4.0.",
        createdAt: now - 940,
        completedAt: now - 912,
        provider: "gemini",
        model: "gemini-2.5-pro",
        state: .completed,
        actions: [
          ChatActionRecord(
            id: "act_11111111111111111111111111111111", step: 1, category: "read",
            summary: "Read tasks (completed)", state: "succeeded"),
          ChatActionRecord(
            id: "act_22222222222222222222222222222222", step: 1, category: "read",
            summary: "Read agents", state: "succeeded"),
          ChatActionRecord(
            id: "act_33333333333333333333333333333333", step: 1, category: "read",
            summary: "Read diagnostics (\(AppStoreDemoIDs.atlas))", state: "succeeded"),
        ],
        assistantReply: """
          **2 tasks are awaiting verification** before cutting `v0.4.0`:

          - @\(AppStoreDemoIDs.mtlsTask) — all 48 dual-pin TLS handshake checks passed on `us-west-2` with zero dropped observer streams.
          - @\(AppStoreDemoIDs.usageCacheTask) — per-provider cached token breakdown verified on iPhone and macOS.

          **Cluster health:** @\(AppStoreDemoIDs.atlas), @\(AppStoreDemoIDs.kestrel), @\(AppStoreDemoIDs.meridian), and @\(AppStoreDemoIDs.sable) all report fresh heartbeats (< 12s) with zero active incidents. Local `qwen3.8:27b-q8_0` is serving on Kestrel at 68 tok/s.
          """
      ),
      ChatTurn(
        id: "turn_22222222222222222222222222222222",
        userPrompt:
          "How much credit usage did we record over the past 7 days across providers?",
        createdAt: now - 410,
        completedAt: now - 395,
        provider: "gemini",
        model: "gemini-2.5-pro",
        state: .completed,
        actions: [
          ChatActionRecord(
            id: "act_44444444444444444444444444444444", step: 1, category: "read",
            summary: "Read usageQuery", state: "succeeded")
        ],
        assistantReply: """
          **108.5 credits** across **93 runs** (`3.23M` tokens, 56% prompt-cache hit rate):

          - **Copilot (`claude-sonnet-4.5`)**: `54.8 credits` · 46 runs on @\(AppStoreDemoIDs.atlas) & @\(AppStoreDemoIDs.elena)
          - **Google Gemini (`gemini-2.5-pro`)**: `32.7 credits` · 23 runs on @\(AppStoreDemoIDs.meridian)
          - **Codex (`gpt-5.3-codex`)**: `21.0 credits` · 16 runs on @\(AppStoreDemoIDs.sable)
          - **Local (`qwen3.8:27b-q8_0`)**: `0 credits` · 8 on-device runs on @\(AppStoreDemoIDs.kestrel)
          """
      ),
    ]
    let mainChat = ChatConversation(
      id: AppStoreDemoIDs.mainChatID,
      binding: binding,
      settings: settings,
      title: "v0.4.0 Release Readiness",
      provider: "gemini",
      model: "gemini-2.5-pro",
      createdAt: now - 1200,
      updatedAt: now - 395,
      turns: mainTurns)
    try await store.saveChat(mainChat)

    let confirmChat = ChatConversation(
      id: AppStoreDemoIDs.confirmChatID,
      binding: binding,
      settings: settings,
      title: "Kestrel Runtime Maintenance",
      provider: "gemini",
      model: "gemini-2.5-pro",
      createdAt: now - 600,
      updatedAt: now - 500,
      turns: [
        ChatTurn(
          id: "turn_33333333333333333333333333333333",
          userPrompt: "Check Kestrel's active work slot before maintenance.",
          createdAt: now - 560,
          completedAt: now - 545,
          provider: "gemini",
          model: "gemini-2.5-pro",
          state: .completed,
          actions: [
            ChatActionRecord(
              id: "act_55555555555555555555555555555555", step: 1, category: "read",
              summary: "Read diagnostics (\(AppStoreDemoIDs.kestrel))", state: "succeeded")
          ],
          assistantReply:
            "@\(AppStoreDemoIDs.kestrel) is idle between benchmark batches with 0 pending reports and all worklog checkpoints flushed."
        )
      ])
    try await store.saveChat(confirmChat)
  }

  static func makeDiagramPNG(chart: Bool) -> Data {
    let size = 360
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard
      let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return Data() }

    if chart {
      ctx.setFillColor(red: 0.95, green: 0.94, blue: 0.99, alpha: 1.0)
      ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
      let heights: [CGFloat] = [70, 115, 145, 130, 195, 235, 275]
      for (i, h) in heights.enumerated() {
        let x = CGFloat(34 + i * 44)
        ctx.setFillColor(
          red: 0.34 + Double(i) * 0.03, green: 0.27 + Double(i) * 0.02, blue: 0.68, alpha: 1.0)
        let bar = CGRect(x: x, y: 42, width: 28, height: h)
        let path = CGPath(
          roundedRect: bar, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.addPath(path)
        ctx.fillPath()
      }
    } else {
      ctx.setFillColor(red: 0.11, green: 0.14, blue: 0.24, alpha: 1.0)
      ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
      ctx.setStrokeColor(red: 0.42, green: 0.72, blue: 0.98, alpha: 0.85)
      ctx.setLineWidth(4)
      let nodes = [
        CGPoint(x: 180, y: 280), CGPoint(x: 85, y: 175),
        CGPoint(x: 275, y: 175), CGPoint(x: 180, y: 80),
      ]
      for target in nodes.dropFirst() {
        ctx.move(to: nodes[0])
        ctx.addLine(to: target)
      }
      ctx.move(to: nodes[1])
      ctx.addLine(to: nodes[3])
      ctx.move(to: nodes[2])
      ctx.addLine(to: nodes[3])
      ctx.strokePath()
      for (idx, pt) in nodes.enumerated() {
        ctx.setFillColor(
          red: idx == 0 ? 0.56 : 0.25, green: idx == 0 ? 0.44 : 0.78,
          blue: idx == 0 ? 0.96 : 0.68, alpha: 1.0)
        ctx.fillEllipse(in: CGRect(x: pt.x - 24, y: pt.y - 24, width: 48, height: 48))
      }
    }

    guard let image = ctx.makeImage() else { return Data() }
    let out = NSMutableData()
    guard
      let dest = CGImageDestinationCreateWithData(
        out, UTType.png.identifier as CFString, 1, nil)
    else { return Data() }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { return Data() }
    return out as Data
  }
}
