import Foundation
import FoundationCore
import Testing

@testable import FoundationMobile

@Suite("Adaptive mobile state", .serialized)
@MainActor
struct AdaptiveMobileTests {
  @Test
  func agentDiagnosticsKeepTheSelectedAgentAndRemainRoutableOffline() {
    let session = MobileSession(preview: true)
    let original = MobileDestination.agent(PreviewIDs.atlas)
    session.navigation.tab = .more
    session.navigation[path: .more] = [original, .agentDiagnostics(PreviewIDs.atlas)]
    #expect(session.navigation.screen(model: session.model).section == .diagnostics)
    #expect(session.navigation.screen(model: session.model).queries.isEmpty)
    #expect(session.navigation[path: .more].first == original)
    #expect(!session.foreground)
    #expect(!session.model.founderAgentControlsAvailable)
    session.navigation[path: .more].removeLast()
    #expect(session.navigation[path: .more] == [original])
    session.navigation[path: .more].append(.diagnostics)
    #expect(session.navigation.screen(model: session.model).section == .diagnostics)
  }

  @Test
  func namedEntityLinksPushExactRecordsWithoutLosingTheOriginalScreen() throws {
    let session = MobileSession(preview: true)
    let navigation = session.navigation
    let original = MobileDestination.task(PreviewIDs.task, list: ReadQuery(.tasks))
    navigation.tab = .tasks
    navigation[path: .tasks] = [original]
    for prefix in [
      "message", "comment", "worklog", "run", "file", "publication", "publication_version",
      "session", "assistance", "device",
    ] {
      let reference = try #require(
        EntityReference(id: "\(prefix)_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"))
      navigation.openReference(reference)
      #expect(navigation[path: .tasks].last == .reference(reference))
      #expect(navigation.screen(model: session.model).queries == [reference.query])
      #expect(navigation[path: .tasks].first == original)
      navigation.paths[.tasks]?.removeLast()
      #expect(navigation[path: .tasks] == [original])
    }
    for id in [
      PreviewIDs.task, PreviewIDs.project, PreviewIDs.atlas, "note_company", "project_adhoc",
    ] {
      let reference = try #require(EntityReference(id: id))
      navigation.openReference(reference)
      #expect(navigation.screen(model: session.model).queries.contains(reference.query))
      let count = navigation[path: .tasks].count
      navigation.openReference(reference)
      #expect(navigation[path: .tasks].count == count)
    }
    #expect(navigation[path: .inbox].isEmpty)
    #expect(session.model.proposals.isEmpty)
  }

  @Test
  func agentDetailsObserveComputerReportsWithoutChangingExecutionSlots() {
    let session = MobileSession(preview: true)
    session.navigation.tab = .more
    session.navigation[path: .more] = [.agent(PreviewIDs.atlas)]
    let screen = session.navigation.screen(model: session.model)
    #expect(screen.section == .agents)
    #expect(
      screen.queries == [
        ReadQuery(.agent, id: PreviewIDs.atlas), ReadQuery(.environment, id: PreviewIDs.atlas),
      ])
  }
  @Test
  func navigationKeepsIndependentPathsFiltersAndTaskSections() throws {
    let session = MobileSession(preview: true)
    let navigation = session.navigation
    let tasks = ReadQuery(.tasks, assignee: PreviewIDs.mira)
    navigation.tab = .tasks
    navigation[path: .tasks] = [.task(PreviewIDs.task, list: tasks)]
    navigation[section: PreviewIDs.task] = .worklogs
    navigation.taskSearch = "onboarding"
    navigation.taskStatus = "completed"
    let screen = navigation.screen(model: session.model)
    #expect(screen.section == .tasks)
    #expect(
      screen.queries == [
        tasks, ReadQuery(.task, id: PreviewIDs.task), ReadQuery(.discussion, id: PreviewIDs.task),
      ])
    navigation.tab = .inbox
    navigation[path: .inbox] = [.conversation("message_retained", list: ReadQuery(.inbox))]
    navigation.tab = .tasks
    #expect(navigation[path: .tasks] == [.task(PreviewIDs.task, list: tasks)])
    #expect(navigation[path: .inbox].count == 1)
    #expect(navigation[section: PreviewIDs.task] == .worklogs)
    #expect(navigation.taskSearch == "onboarding")
    #expect(navigation.taskStatus == "completed")
    navigation.noteScope = "project"
    navigation[noteTarget: "project"] = PreviewIDs.project
    navigation.noteScope = "agent"
    #expect(navigation.noteQuery == nil)
    navigation[noteTarget: "agent"] = PreviewIDs.ember
    #expect(navigation.noteQuery == ReadQuery(.note, id: PreviewIDs.ember, scope: "agent"))
    navigation.noteScope = "project"
    #expect(navigation.noteQuery == ReadQuery(.note, id: PreviewIDs.project, scope: "project"))
  }

  @Test(arguments: MobileTaskSection.allCases)
  func visibleTaskSectionOwnsOnlyItsRelevantObservation(section: MobileTaskSection) {
    let session = MobileSession(preview: true)
    let navigation = session.navigation
    let list = ReadQuery(.tasks)
    navigation.tab = .tasks
    navigation[path: .tasks] = [.task(PreviewIDs.task, list: list)]
    navigation[section: PreviewIDs.task] = section
    let queries = navigation.screen(model: session.model).queries
    #expect(queries.prefix(2) == [list, ReadQuery(.task, id: PreviewIDs.task)])
    #expect(
      queries == [list, ReadQuery(.task, id: PreviewIDs.task)]
        + section.queries(taskID: PreviewIDs.task))
    navigation.tab = .more
    #expect(navigation.screen(model: session.model).queries.isEmpty)
    #expect(navigation[path: .tasks].count == 1)
  }

  @Test
  func taskFiltersIncludeProjectExplicitAssigneeAndArchivedRecords() {
    let session = MobileSession(preview: true)
    let navigation = session.navigation
    navigation.taskMine = false
    navigation.taskFilters.project = PreviewIDs.project
    navigation.taskFilters.assignee = PreviewIDs.atlas
    navigation.taskFilters.archived = true
    navigation.taskStatus = "completed"
    #expect(
      navigation.taskQuery(actorID: PreviewIDs.mira)
        == ReadQuery(
          .tasks, project: PreviewIDs.project, assignee: PreviewIDs.atlas,
          status: "completed", archived: true))
    navigation.taskMine = true
    #expect(navigation.taskQuery(actorID: PreviewIDs.mira).assignee == PreviewIDs.mira)
  }

  @Test
  func combinedActivityObservesBothSourcesAndFiltersReleaseIrrelevantSources() {
    let session = MobileSession(preview: true)
    let navigation = session.navigation
    let list = ReadQuery(.tasks)
    navigation.tab = .tasks
    navigation[path: .tasks] = [.task(PreviewIDs.task, list: list)]
    navigation[section: PreviewIDs.task] = .activity
    #expect(
      navigation.screen(model: session.model).queries == [
        list, ReadQuery(.task, id: PreviewIDs.task),
        ReadQuery(.discussion, id: PreviewIDs.task), ReadQuery(.runs, id: PreviewIDs.task),
      ])
    navigation[section: PreviewIDs.task] = MobileTaskSection(filter: .runs)
    #expect(
      navigation.screen(model: session.model).queries == [
        list, ReadQuery(.task, id: PreviewIDs.task), ReadQuery(.runs, id: PreviewIDs.task),
      ])
    navigation[section: PreviewIDs.task] = MobileTaskSection(filter: .comments)
    #expect(
      !navigation.screen(model: session.model).queries.contains(
        ReadQuery(.runs, id: PreviewIDs.task)))
  }

  @Test
  func displayedPhoneMessageAcknowledgesReadingButBackgroundFetchAndSentRepliesDoNot() async throws
  {
    let root = try fixtureDirectory()
    let session = MobileSession(preview: true, root: root)
    await session.activate()
    let model = session.model
    let incoming = try #require(model.resource(ReadQuery(.inbox)).items.first)
    let id = try incoming.requiredString("id")
    await model.load(ReadQuery(.message, id: id))
    #expect(model.proposals.isEmpty)
    #expect(model.resource(ReadQuery(.message, id: id)).value?["read_at"] == nil)
    await model.acknowledgeDisplayedMessage(incoming)
    let read = try #require(model.resource(ReadQuery(.message, id: id)).value)
    #expect((read["read_at"]?.integer ?? 0) > 0)
    #expect(read["state"] == incoming["state"])
    #expect(model.notice == "CLI warnings: Preview change only; nothing was published or executed.")
    #expect(session.errorNotice == nil)
    #expect(session.warningNotice == model.notice)
    var parent = read
    let recipient = try read.requiredString("sender_id")
    for turn in 1...2 {
      let request = EditorRequest(.reply, target: try parent.requiredString("id"), basis: parent)
      var draft = EditorDraft(request: request, actorID: PreviewIDs.mira)
      #expect(draft.recipient == recipient)
      #expect(draft.responseRequested)
      draft.body = "Phone follow-up \(turn)"
      let proposal = try await model.perform(draft.mutation(for: request))
      parent = try #require(proposal.result)
      #expect(parent["recipient_id"]?.string == recipient)
      #expect(parent["sender_id"]?.string == PreviewIDs.mira)
      await model.acknowledgeDisplayedMessage(parent)
    }
    #expect(model.proposals.filter { $0.mutation.kind == .messageRead }.count == 1)
    #expect(model.resource(ReadQuery(.provider)).value == nil)
    await session.close()
    try FileManager.default.removeItem(at: root)
  }

  @Test(arguments: [false, true])
  func successfulOperationsStayQuietAndWarningsRemainNonmodal(hasWarnings: Bool) async throws {
    let root = try fixtureDirectory()
    let warning = "Review the delivery receipt."
    let client = OperationFeedbackCLI(warnings: hasWarnings ? [warning] : [])
    let session = MobileSession(preview: true, root: root, client: client)
    await session.activate()
    let proposal = try await session.model.perform(feedbackMessage)
    #expect(proposal.state == .accepted)
    let success = "Preview action simulated. Nothing was published or executed."
    let expected: AppNotice =
      hasWarnings ? .warning(success + "\nCLI warnings: " + warning) : .success(success)
    #expect(session.model.feedback == expected)
    #expect(session.model.notice == expected.message)
    #expect(session.errorNotice == nil)
    #expect(session.warningNotice == (hasWarnings ? expected.message : nil))
    session.errorNotice = nil
    #expect(session.model.feedback == expected)
    session.dismissWarning()
    #expect(session.model.feedback == (hasWarnings ? nil : expected))
    await session.close()
    try FileManager.default.removeItem(at: root)
  }

  @Test
  func explicitErrorsStillRequestAlertsAndCannotBeDismissedAsWarnings() throws {
    let root = try fixtureDirectory()
    let session = MobileSession(preview: true, root: root)
    let message = "The current draft could not be saved."
    session.model.notice = message
    #expect(session.model.feedback == .error(message))
    #expect(session.errorNotice == message)
    #expect(session.warningNotice == nil)
    session.dismissWarning()
    #expect(session.errorNotice == message)
    session.errorNotice = nil
    #expect(session.model.feedback == nil)
    try FileManager.default.removeItem(at: root)
  }

  @Test
  func uncertainOperationsStillRequestErrorAlertsAndRetainTheOriginalProposal() async throws {
    let root = try fixtureDirectory()
    let client = OperationFeedbackCLI(losesAcknowledgement: true)
    let session = MobileSession(preview: true, root: root, client: client)
    await session.activate()
    do {
      _ = try await session.model.perform(feedbackMessage)
      Issue.record("A lost acknowledgement must not be reported as a successful operation.")
    } catch let failure as CLIFailure {
      #expect(failure.code == "unavailable")
    }
    let proposal = try #require(session.model.unresolved.first)
    #expect(proposal.state == .uncertain)
    let message = try #require(session.errorNotice)
    #expect(message.contains("Outcome unknown."))
    #expect(session.model.feedback == .error(message))
    #expect(session.warningNotice == nil)
    session.dismissWarning()
    #expect(session.errorNotice == message)
    session.errorNotice = nil
    #expect(session.model.feedback == nil)
    #expect(session.model.unresolved.first?.id == proposal.id)
    await session.close()
    try FileManager.default.removeItem(at: root)
  }

  private var feedbackMessage: Mutation {
    Mutation(
      .messageSend,
      body: .object([
        "recipient_id": .string(PreviewIDs.atlas), "body": .string("Phone feedback fixture"),
        "kind": .string("direct"), "origin": .string("human"), "response_requested": .bool(false),
      ]))
  }

  @Test
  func recordIdentitiesRemainStableWhenRowsMoveOrContentChanges() throws {
    let first = JSONValue.object(["id": .string("run_first"), "summary": .string("Old summary")])
    let edited = JSONValue.object([
      "id": .string("run_first"), "summary": .string("Revised summary"),
    ])
    let second = JSONValue.object(["id": .string("run_second")])
    let original = try PhoneRecordItem.identify([first, second], kind: .runs)
    let reordered = try PhoneRecordItem.identify([second, edited], kind: .runs)
    #expect(original[0].id == reordered[1].id)
    #expect(original[1].id == reordered[0].id)
    let history = try PhoneRecordItem.identify(
      [
        .object(["sequence": .integer(8)]), .object(["sequence": .integer(9)]),
      ], kind: .taskHistory)
    #expect(history[0].id != history[1].id)
    let guides = try PhoneRecordItem.identify(
      [
        .object(["path": .string("COMMANDS.md")]), .object(["path": .string("SCHEMA.md")]),
      ], kind: .guides)
    #expect(guides[0].id != guides[1].id)
    #expect(throws: CLIFailure.self) { try PhoneRecordItem.identify([first, first], kind: .runs) }
    #expect(throws: CLIFailure.self) { try PhoneRecordItem.identify([.object([:])], kind: .runs) }
  }

  @Test
  func rapidReactivationWaitsForOwnedCleanupAndRetainsOpenContext() async throws {
    let root = try fixtureDirectory()
    let client = DelayedCloseCLI()
    let session = MobileSession(preview: true, root: root, client: client)
    await session.activate()
    #expect(session.manualAvailable)
    session.navigation.tab = .tasks
    session.navigation[path: .tasks] = [.task(PreviewIDs.task, list: ReadQuery(.tasks))]
    session.navigation[section: PreviewIDs.task] = .comments
    let stopping = Task { await session.suspend() }
    await client.waitForClose()
    #expect(!session.manualAvailable)
    let reactivating = Task { await session.activate() }
    await client.releaseClose()
    await stopping.value
    await reactivating.value
    #expect(session.foreground)
    #expect(session.model.connected)
    #expect(session.manualAvailable)
    #expect(session.navigation[path: .tasks].count == 1)
    #expect(session.navigation[section: PreviewIDs.task] == .comments)
    #expect(session.model.proposals.isEmpty)
    await session.close()
    try FileManager.default.removeItem(at: root)
  }

  @Test
  func chatTabSyncsNavigationRunsNonDestructiveReadsAndConfirmsDestructiveMutations() async throws {
    #expect(MobileTab.allCases.map(\.rawValue) == ["Home", "Chat", "Tasks", "Inbox", "More"])

    let credStore = InMemoryMobileChatCredentialStore()
    let mobileClient = MobileChatModelClient(credentialStore: credStore)
    let beforeSave = await mobileClient.discoverProviders(
      cli: PreviewCLI(), settings: .init(executable: "/embedded"))
    #expect(beforeSave.allSatisfy { !$0.ready })
    try credStore.save(
      MobileChatProviderConfig(providerID: "openai", apiKey: "sk-fixture", customModel: "gpt-4.1"))
    let afterSave = await mobileClient.discoverProviders(
      cli: PreviewCLI(), settings: .init(executable: "/embedded"))
    #expect(afterSave.first(where: { $0.id == "openai" })?.ready == true)

    let root = try fixtureDirectory()
    let session = MobileSession(preview: true, root: root)
    await session.activate()
    session.navigation.tab = .chat
    #expect(session.navigation.screen(model: session.model).section == .chat)

    // 1. Non-destructive multi-step read executes automatically without confirmation.
    await session.model.sendChatPrompt("Summarize pending inbox messages and tasks")
    #expect(session.model.pendingChatConfirmation == nil)
    let firstTurn = try #require(session.model.selectedChat?.turns.last)
    #expect(firstTurn.state == .completed)
    #expect(firstTurn.actions.count == 2)
    #expect(firstTurn.actions.allSatisfy { $0.state == "succeeded" })

    // 2. Destructive runtimeReset pauses for confirmation; denying skips execution.
    let denyTask = Task { await session.model.sendChatPrompt("Reset Atlas runtime") }
    for _ in 0..<50 where session.model.pendingChatConfirmation == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    #expect(session.model.pendingChatConfirmation != nil)
    session.model.resolveChatConfirmation(approved: false)
    await denyTask.value
    #expect(session.model.selectedChat?.turns.last?.actions.first?.state == "declined")
    #expect(session.model.proposals.isEmpty)

    // 3. Approving executes the destructive mutation.
    let allowTask = Task { await session.model.sendChatPrompt("Reset Atlas runtime") }
    for _ in 0..<50 where session.model.pendingChatConfirmation == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    session.model.resolveChatConfirmation(approved: true)
    await allowTask.value
    #expect(session.model.selectedChat?.turns.last?.actions.first?.state == "succeeded")
    #expect(session.model.proposals.contains { $0.mutation.kind == .runtimeReset })

    // 4. Chat navigation callback syncs MobileNavigation tab and path.
    session.model.selectedTaskID = PreviewIDs.task
    session.model.section = .tasks
    session.model.onChatNavigate?(.tasks)
    #expect(session.navigation.tab == .tasks)
    #expect(session.navigation[path: .tasks].count == 1)

    await session.close()
    try FileManager.default.removeItem(at: root)
  }

  private func fixtureDirectory() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(
      "FoundationAdaptiveTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(
      at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    return root
  }
}

private actor OperationFeedbackCLI: AgentCLI {
  private let preview = PreviewCLI()
  private let warnings: [String]
  private let losesAcknowledgement: Bool

  init(warnings: [String] = [], losesAcknowledgement: Bool = false) {
    self.warnings = warnings
    self.losesAcknowledgement = losesAcknowledgement
  }

  func query(_ query: ReadQuery) async throws -> CLIResponse { try await preview.query(query) }
  func mutate(_ mutation: Mutation, operationID: String) async throws -> CLIResponse {
    let response = try await preview.mutate(mutation, operationID: operationID)
    if losesAcknowledgement {
      throw CLIFailure(
        code: "unavailable", message: "Fixture lost the accepted response", retryable: true)
    }
    return CLIResponse(
      data: response.data, operationID: response.operationID, warnings: warnings)
  }
  func observations() async -> AsyncThrowingStream<ObservationEvent, any Error> {
    await preview.observations()
  }
  func watch(since: String?) async -> AsyncThrowingStream<JSONValue, any Error> {
    await preview.watch(since: since)
  }
  func setSubscriptions(_ queries: [ReadQuery]) async throws {
    try await preview.setSubscriptions(queries)
  }
  func close() async { await preview.close() }
}

private actor DelayedCloseCLI: AgentCLI {
  private let preview = PreviewCLI()
  private var closing = false
  private var shouldDelay = true
  private var pendingClose: CheckedContinuation<Void, Never>?
  private var closeWaiter: CheckedContinuation<Void, Never>?

  func query(_ query: ReadQuery) async throws -> CLIResponse { try await preview.query(query) }
  func mutate(_ mutation: Mutation, operationID: String) async throws -> CLIResponse {
    try await preview.mutate(mutation, operationID: operationID)
  }
  func observations() async -> AsyncThrowingStream<ObservationEvent, any Error> {
    await preview.observations()
  }
  func watch(since: String?) async -> AsyncThrowingStream<JSONValue, any Error> {
    await preview.watch(since: since)
  }
  func setSubscriptions(_ queries: [ReadQuery]) async throws {
    try await preview.setSubscriptions(queries)
  }
  func close() async {
    if shouldDelay {
      shouldDelay = false
      closing = true
      await withCheckedContinuation {
        pendingClose = $0
        closeWaiter?.resume()
        closeWaiter = nil
      }
    }
    await preview.close()
  }
  func waitForClose() async {
    if closing { return }
    await withCheckedContinuation { closeWaiter = $0 }
  }
  func releaseClose() {
    pendingClose?.resume()
    pendingClose = nil
  }
}
