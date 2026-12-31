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
  func historyOffersBoundedPageViewsAndVersionPrefixLookup() async throws {
    let session = MobileSession(preview: true)
    await session.prepareOffline()
    let model = session.model
    let report = try await model.historyPage(.init(.foundationHistory, limit: 1))
    #expect(report.entries.map(\.version) == ["0.3.95"])
    #expect(report.partial)
    let next = try #require(report.nextCursor)
    let second = try await model.historyPage(.init(.foundationHistory, cursor: next, limit: 1))
    #expect(second.entries.map(\.version) == ["0.3.94"])
    let impact = try await model.historyPage(
      .init(.foundationHistory, start: "0.3.93", end: "0.3.94", view: .impact))
    #expect(impact.entries.map(\.version) == ["0.3.94"])
    let overview = try await model.historyPage(.init(.foundationHistory, view: .overview))
    #expect(overview.entries.first?.status == "milestone")
    let matches = try await model.historyPage(.init(.foundationHistory, limit: 6, search: "0.3.93"))
    #expect(matches.entries.map(\.version) == ["0.3.93"])
    #expect(await model.savedHistory().isEmpty)
  }
}
