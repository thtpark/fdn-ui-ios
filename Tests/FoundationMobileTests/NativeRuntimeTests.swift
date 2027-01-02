import Foundation
import FoundationCore
import XCTest

@testable import FoundationMobile

@MainActor
final class NativeRuntimeTests: XCTestCase {
  private struct RuntimeSource: Decodable {
    let version: String
    let commit: String
  }

  private func directory() throws -> URL {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("FoundationMobileTests-\(UUID().uuidString)", isDirectory: true)
      .resolvingSymlinksInPath()
    try FileManager.default.createDirectory(
      at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    return root.resolvingSymlinksInPath()
  }

  func testEmbeddedVersionHistoryWorksBeforeEnrollment() async throws {
    let root = try directory()
    let native = try NativeRuntime(root: root.appendingPathComponent("Runtime"))
    addTeardownBlock {
      try await native.close()
      try FileManager.default.removeItem(at: root)
    }
    let client = EmbeddedCLI(runtime: native)
    let full = try await client.query(ReadQuery(.foundationHistory))
    let history = try FoundationVersionHistory(data: full.data)
    XCTAssertTrue(history.partial)
    XCTAssertLessThanOrEqual(history.entries.count, 50)
    let versions = Array(history.entries.prefix(3))
    guard versions.count == 3 else { return XCTFail("Expected three recent milestones") }
    let start = versions[2].version
    let end = versions[0].version
    let bounded = try await client.query(
      ReadQuery(.foundationHistory, start: start, end: end))
    let range = try FoundationVersionHistory(data: bounded.data)
    XCTAssertEqual(range.entries, Array(versions.prefix(2)))
    let head = try await client.query(ReadQuery(.foundationHistory, limit: 1))
    let first = try FoundationVersionHistory(data: head.data)
    let cursor = try XCTUnwrap(first.nextCursor)
    let older = try await client.query(
      ReadQuery(.foundationHistory, cursor: cursor, limit: 1))
    XCTAssertEqual(try FoundationVersionHistory(data: older.data).entries.first, versions[1])
    let overview = try await client.query(ReadQuery(.foundationHistory, view: .overview))
    XCTAssertEqual(try FoundationVersionHistory(data: overview.data).entries.first?.status, "milestone")
    let impact = try await client.query(
      ReadQuery(.foundationHistory, start: start, end: end, view: .impact))
    let guided = range.entries.filter { $0.migrations?.isEmpty == false }
    XCTAssertEqual(try FoundationVersionHistory(data: impact.data).entries, guided)
    let search = try await client.query(ReadQuery(.foundationHistory, limit: 6, search: end))
    XCTAssertEqual(try FoundationVersionHistory(data: search.data).entries.first, versions.first)
    do {
      _ = try await client.query(ReadQuery(.serverHistory))
      XCTFail("Server history requires an active connection.")
    } catch { XCTAssertEqual((error as? CLIFailure)?.code, "unavailable") }
    let status = try await native.status()
    XCTAssertEqual(status["state"]?.string, "inactive")
  }

  func testActualEmbeddedGoVersionGuideAndExplicitUnsupportedOperations() async throws {
    let root = try directory()
    let native = try NativeRuntime(root: root.appendingPathComponent("Runtime"))
    addTeardownBlock {
      try await native.close()
      try FileManager.default.removeItem(at: root)
    }
    let client = EmbeddedCLI(runtime: native)
    do {
      let duplicate = try NativeRuntime(root: root.appendingPathComponent("Runtime"))
      try await duplicate.close()
      XCTFail("Another Swift wrapper must not borrow the owned native handle.")
    } catch { XCTAssertEqual((error as? CLIFailure)?.code, "conflict") }
    let version = try await client.query(ReadQuery(.version))
    XCTAssertEqual(version.data["api_version"]?.integer, 2)
    XCTAssertEqual(version.data["schema_version"]?.integer, 2)
    let manifestURL = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Artifacts/FoundationRuntime.source.json")
    let source = try JSONDecoder().decode(
      RuntimeSource.self, from: Data(contentsOf: manifestURL))
    XCTAssertEqual(version.data["version"]?.string, "\(source.version)-dev")
    XCTAssertEqual(version.data["commit"]?.string, source.commit)
    let commands = try await client.query(ReadQuery(.help)).data["commands"]?.array
    XCTAssertTrue(commands?.contains(.string("agent recover-work")) == true)
    XCTAssertTrue(commands?.contains(.string("agent operation")) == true)
    let guide = try await client.query(ReadQuery(.guide, id: "COMMANDS.md"))
    XCTAssertTrue(guide.data["content"]?.string?.contains("discussion show") == true)
    XCTAssertTrue(guide.data["content"]?.string?.contains("file transfer") == true)
    XCTAssertTrue(guide.data["content"]?.string?.contains("publication versions") == true)
    XCTAssertTrue(guide.data["content"]?.string?.contains("agent usage-query") == true)
    XCTAssertTrue(guide.data["content"]?.string?.contains("agent usage-reset") == true)
    let status = try await native.status()
    XCTAssertEqual(status["state"]?.string, "inactive")
    XCTAssertEqual(status["controller"]?.boolean, false)
    XCTAssertEqual(status["provider_execution"]?.boolean, false)
    do {
      _ = try await native.call(.object(["op": .string("work run")]))
      XCTFail("Unallowlisted native operation must fail.")
    } catch { XCTAssertEqual((error as? CLIFailure)?.code, "permission-denied") }
    do {
      try await native.start()
      XCTFail("Starting without this phone's approved profile must fail.")
    } catch { XCTAssertEqual((error as? CLIFailure)?.code, "prerequisite") }
  }

  func testPreparedPhoneKeysAreIndependentRetainedAndPublicOnly() async throws {
    let root = try directory()
    let path = root.appendingPathComponent("Runtime")
    let native = try NativeRuntime(root: path)
    addTeardownBlock {
      try await native.close()
      try FileManager.default.removeItem(at: root)
    }
    let request = try await native.prepare(name: "Founder Phone Fixture")
    let replay = try await native.prepare(name: "Founder Phone Fixture")
    XCTAssertEqual(request, replay)
    XCTAssertNotNil(request["request_id"]?.string)
    XCTAssertNotNil(request["ssh_key"]?.string)
    XCTAssertNotNil(request["auth_key"]?.string)
    XCTAssertFalse(String(decoding: try request.encoded(), as: UTF8.self).contains("PRIVATE KEY"))
    let attributes = try FileManager.default.attributesOfItem(
      atPath: path.appendingPathComponent("identity/device.json").path)
    XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    do {
      _ = try await native.prepare(name: "Different Phone")
      XCTFail("Preparing a different identity must not replace retained keys.")
    } catch { XCTAssertEqual((error as? CLIFailure)?.code, "conflict") }
    try await native.stop()
    let afterStop = try await native.prepare(name: "Founder Phone Fixture")
    XCTAssertEqual(afterStop, request)
  }

  func testPreviewForegroundLifecyclePreservesExactProposalWithoutInference() async throws {
    let root = try directory()
    let preview = PreviewCLI()
    let session = MobileSession(preview: true, root: root, client: preview)
    await session.activate()
    XCTAssertTrue(session.manualAvailable)
    let mutation = Mutation(
      .messageSend,
      body: .object([
        "recipient_id": .string(PreviewIDs.ember), "body": .string("A fictional phone message."),
        "kind": .string("direct"), "origin": .string("human"), "response_requested": .bool(false),
      ]))
    let proposal = try await session.model.perform(mutation)
    XCTAssertEqual(proposal.state, .accepted)
    await session.suspend()
    XCTAssertFalse(session.foreground)
    XCTAssertFalse(session.model.connected)
    XCTAssertFalse(session.manualAvailable)
    await session.activate()
    XCTAssertTrue(session.manualAvailable)
    XCTAssertEqual(session.model.proposals.first?.id, proposal.id)
    XCTAssertEqual(session.model.proposals.first?.state, .accepted)

    // Founder on mobile can also request sign-in (including in AI mode) to switch accounts/API keys.
    _ = try await session.model.perform(
      Mutation(
        .mode, target: PreviewIDs.mira,
        body: .object(["mode": .string("ai"), "reason": .string("Switch Founder to AI mode")]),
        revision: 1))
    XCTAssertFalse(session.manualAvailable)
    XCTAssertTrue(session.model.founderAgentControlsAvailable)
    let signInProposal = try await session.model.perform(
      Mutation(
        .signInRequest, target: PreviewIDs.atlas,
        body: .object([
          "provider": .string("antigravity"),
          "reason": .string("Switch Agent2 Antigravity account to API key from iPhone"),
        ])))
    XCTAssertEqual(signInProposal.state, .accepted)

    // Founder on mobile can query credit usages by date range and reset an agent's counter even in AI mode.
    let now = Int64(Date().timeIntervalSince1970)
    let queried = try await session.model.queryUsage(
      start: String(now - 86_400), end: String(now + 60))
    XCTAssertEqual(queried.totals.credits, "1.7")

    let resetProposal = try await session.model.perform(
      Mutation(
        .usageReset, target: PreviewIDs.atlas,
        body: .object(["reason": .string("Reset Atlas counter from iPhone")]),
        revision: 1))
    XCTAssertEqual(resetProposal.state, .accepted)
    XCTAssertEqual(resetProposal.result?["totals"]?["credits"]?.string, "0")

    let historical = try await session.model.queryUsage(
      start: String(now - 86_400), end: String(now + 60))
    XCTAssertEqual(historical.totals.credits, "1.7")

    await session.close()
    try FileManager.default.removeItem(at: root)
  }
}
