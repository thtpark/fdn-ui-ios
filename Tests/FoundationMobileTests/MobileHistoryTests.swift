import FoundationCore
import Testing

@testable import FoundationMobile

@Suite("Version history")
@MainActor
struct MobileHistoryTests {
  @Test
  func historyOpensOfflineWithoutSubscribingToTheServer() async throws {
    let session = MobileSession(preview: true)
    let nav = session.navigation
    nav.tab = .library
    nav[path: .library] = [.versionHistory]
    let screen = nav.screen(model: session.model)
    #expect(screen.section == .help)
    #expect(screen.queries.isEmpty)
    let query = ReadQuery(.foundationHistory)
    await session.prepareOffline()
    await session.model.loadOffline(query)
    let data = try #require(session.model.resource(query).value)
    let history = try FoundationVersionHistory(data: data)
    #expect(!history.entries.isEmpty)
    #expect(!session.model.connected)
    #expect(session.model.resource(ReadQuery(.serverHistory)).value == nil)
  }

  @Test
  func rangeIsExclusiveAtStartAndFiltersMigrationsNewestFirst() throws {
    let history = try FoundationVersionHistory(
      data: .object([
        "from": .string(""), "to": .string("0.3.11"), "summary": .string("Changes"),
        "entries": .array([
          .object([
            "version": .string("0.3.9"), "status": .string("tagged"),
            "summary": .string("First"),
          ]),
          .object([
            "version": .string("0.3.10"), "status": .string("source"),
            "summary": .string("Second"), "migrations": .array([.string("Back up first.")]),
          ]),
          .object([
            "version": .string("0.3.11"), "status": .string("unreleased"),
            "summary": .string("Third"), "migrations": .array([]),
          ]),
        ]),
      ]))
    var filter = MobileHistoryFilter()
    #expect(try filter.matching(history).map(\.version) == ["0.3.11", "0.3.10", "0.3.9"])
    filter.migrationsOnly = true
    #expect(try filter.matching(history).map(\.version) == ["0.3.10"])
    filter = MobileHistoryFilter(after: "0.3.9", through: "0.3.10")
    #expect(try filter.matching(history).map(\.version) == ["0.3.10"])
    filter.after = "0.3.10"
    #expect(try filter.matching(history).isEmpty)
    filter.after = "0.3.11"
    #expect(throws: CLIFailure.self) { try filter.matching(history) }
  }
}
