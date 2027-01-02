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
    session.navigation.tab = .agents
    session.navigation[path: .agents] = [original, .agentDiagnostics(PreviewIDs.atlas)]
    #expect(session.navigation.screen(model: session.model).section == .diagnostics)
    #expect(session.navigation.screen(model: session.model).queries.isEmpty)
    #expect(session.navigation[path: .agents].first == original)
    #expect(!session.foreground)
    #expect(!session.model.founderAgentControlsAvailable)
    session.navigation[path: .agents].removeLast()
    #expect(session.navigation[path: .agents] == [original])
    session.navigation[path: .agents].append(.diagnostics)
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
    #expect(navigation[path: .messages].isEmpty)
    #expect(session.model.proposals.isEmpty)
  }

  @Test
  func agentDetailsObserveComputerReportsWithoutChangingExecutionSlots() {
    let session = MobileSession(preview: true)
    session.navigation.tab = .agents
    session.navigation[path: .agents] = [.agent(PreviewIDs.atlas)]
    let screen = session.navigation.screen(model: session.model)
    #expect(screen.section == .agents)
    #expect(
      screen.queries == [
        ReadQuery(.agent, id: PreviewIDs.atlas), ReadQuery(.environment, id: PreviewIDs.atlas),
      ])
    session.navigation.openCreditUsage(agentID: PreviewIDs.atlas, model: session.model)
    #expect(session.model.selectedUsageAgentID == PreviewIDs.atlas)
    #expect(session.navigation[path: .agents].last == .usage)
    #expect(session.navigation.screen(model: session.model).section == .usage)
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
    navigation.tab = .messages
    navigation[path: .messages] = [.room(PreviewIDs.atlasRoom)]
    navigation.tab = .tasks
    #expect(navigation[path: .tasks] == [.task(PreviewIDs.task, list: tasks)])
    #expect(navigation[path: .messages].count == 1)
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
    navigation.tab = .library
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
    await model.load(ReadQuery(.inbox))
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

  @Test(arguments: MobileDeviceIdiom.allCases)
  func retryDiagnosticsPreserveTaskAndRunFilter(_ idiom: MobileDeviceIdiom) async throws {
    let root = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let session = MobileSession(preview: true, root: root, deviceIdiom: idiom)
    let nav = session.navigation
    let task = JSONValue.object([
      "id": .string(PreviewIDs.task), "assignee_id": .string(PreviewIDs.atlas),
      "status": .string("paused"), "unsafe_retry": .bool(true),
      "waiting": .object(["kind": .string("retry")]),
    ])
    #expect(nav.retryDiagnostics(for: task, model: session.model) == nil)
    await session.activate()
    let original = MobileDestination.task(PreviewIDs.task, list: ReadQuery(.tasks))
    nav.tab = .tasks
    nav[path: .tasks] = [original]
    nav[section: PreviewIDs.task] = .runs
    let destination = try #require(nav.retryDiagnostics(for: task, model: session.model))
    #expect(destination == .agentDiagnostics(PreviewIDs.atlas))
    nav[path: .tasks].append(destination)
    #expect(nav.screen(model: session.model).section == .diagnostics)
    nav[path: .tasks].removeLast()
    #expect(nav[path: .tasks] == [original])
    #expect(
      nav.screen(model: session.model).queries.contains(ReadQuery(.runs, id: PreviewIDs.task)))
    #expect(session.model.proposals.isEmpty)
    await session.close()
  }

  @Test
  func retryDiagnosticsRespectCurrentIdentityAndTaskState() async throws {
    let root = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let session = MobileSession(preview: true, root: root, client: PreviewCLI(founder: false))
    await session.activate()
    func destination(_ id: String, _ kind: String = "retry") -> MobileDestination? {
      let task = JSONValue.object([
        "assignee_id": .string(id), "status": .string("paused"),
        "waiting": .object(["kind": .string(kind)]),
      ])
      return session.navigation.retryDiagnostics(for: task, model: session.model)
    }
    #expect(destination(PreviewIDs.mira) == .agentDiagnostics(PreviewIDs.mira))
    #expect(destination(PreviewIDs.atlas) == nil)
    #expect(destination(PreviewIDs.mira, "clarification") == nil)
    #expect(destination(PreviewIDs.project) == nil)
    #expect(destination("") == nil)
    #expect(session.model.proposals.isEmpty)
    await session.close()
  }

  @Test
  func appStoreScreenshotSessionLoadsValidatedDemoDataWithoutPreviewBanner() async throws {
    let root = try fixtureDirectory()
    let session = MobileSession(screenshots: true, screenshotPage: "chat", root: root)
    await session.activate()
    #expect(!session.preview)
    #expect(session.screenshots)
    #expect(session.model.connected)
    #expect(session.model.actor?.name == "Elena Vance")
    #expect(session.navigation.tab == .messages)
    #expect(session.navigation[path: .messages] == [.aiAssistant])
    #expect(session.model.chats.count == 2)
    #expect(session.model.chatProviders.contains { $0.id == "gemini" && $0.ready })

    let queries: [ReadQuery] = [
      ReadQuery(.tasks),
      ReadQuery(.taskSummary),
      ReadQuery(.task, id: AppStoreDemoIDs.mtlsTask),
      ReadQuery(.discussion, id: AppStoreDemoIDs.mtlsTask),
      ReadQuery(.runs, id: AppStoreDemoIDs.mtlsTask),
      ReadQuery(.rooms),
      ReadQuery(.room, id: AppStoreDemoIDs.atlasRoom),
      ReadQuery(.roomMessages, id: AppStoreDemoIDs.atlasRoom),
      ReadQuery(.files),
      ReadQuery(.publications),
      ReadQuery(.note, scope: "company"),
      ReadQuery(.diagnostics, id: AppStoreDemoIDs.atlas),
      ReadQuery(.environment, id: AppStoreDemoIDs.atlas),
      ReadQuery(.usage, id: AppStoreDemoIDs.atlas),
      ReadQuery(.usageQuery, id: "", start: "0", end: "9999999999"),
    ]
    for q in queries {
      await session.model.load(q)
      #expect(session.model.resource(q).failure == nil, "Query failed: \(q)")
    }

    let firstFile = try #require(session.model.resource(ReadQuery(.files)).items.first)
    let attachment = try FileAttachment(firstFile)
    let cachedURL = try await session.model.previewAttachment(attachment)
    #expect(FileManager.default.fileExists(atPath: cachedURL.path))

    for page in [
      "home", "tasks-focus", "tasks-list", "tasks-board", "task-detail", "messages",
      "room-conversation", "agents", "agent-detail", "agent-diagnostics", "credit-usage",
      "shared-notes", "shared-files", "publications", "more", "library", "account",
    ] {
      session.applyScreenshotPage(page)
      await session.show(session.navigation.screen(model: session.model))
      #expect(session.errorNotice == nil)
    }

    await session.close()
    try FileManager.default.removeItem(at: root)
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
    #expect(MobileTab.allCases.map(\.rawValue) == ["Tasks", "Messages", "Agents", "Library"])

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
    session.navigation.tab = .messages
    session.navigation[path: .messages] = [.aiAssistant]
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

    session.model.selectedRoomID = PreviewIDs.groupRoom
    session.model.section = .messages
    session.model.onChatNavigate?(.messages)
    #expect(session.navigation.tab == .messages)
    #expect(session.navigation[path: .messages] == [.room(PreviewIDs.groupRoom)])

    // 5. Mobile room messaging: create group room, send & reply, and record read receipt.
    let created = try await session.model.perform(
      Mutation(
        .roomCreate,
        body: .object([
          "kind": .string("group"),
          "name": .string("Mobile Ops"),
          "member_ids": .array([.string(PreviewIDs.atlas), .string(PreviewIDs.ember)]),
        ])),
      notifyOnSuccess: false)
    let roomID = try #require(created.result?.id)
    let firstMsg = try await session.model.perform(
      Mutation(
        .roomSend,
        target: roomID,
        body: .object(["body": .string("Hello team from iPhone"), "origin": .string("human")])),
      notifyOnSuccess: false)
    let firstID = try #require(firstMsg.result?.id)
    let replyMsg = try await session.model.perform(
      Mutation(
        .roomSend,
        target: roomID,
        body: .object([
          "body": .string("Following up with reply quote"),
          "origin": .string("human"),
          "reply_to_id": .string(firstID),
        ])),
      notifyOnSuccess: false)
    let replyRecord = try RoomMessageRecord(#require(replyMsg.result))
    #expect(replyRecord.replyToID == firstID)
    #expect(replyRecord.replyPreview?.id == firstID)

    await session.close()
    try FileManager.default.removeItem(at: root)
  }

  @Test
  func backgroundingDoesNotCancelInFlightChatAndGeminiAcceptsLargePrompts() async throws {
    let root = try fixtureDirectory()
    let slowChat = SlowChatModelClient()
    let credStore = InMemoryMobileChatCredentialStore(initial: [
      MobileChatProviderConfig(providerID: "gemini", apiKey: "gemini-fixture-key")
    ])
    let session = MobileSession(
      preview: true, root: root, credentialStore: credStore, chatModelClient: slowChat)
    await session.activate()
    #expect(session.foreground)
    #expect(session.model.connected)

    // Start a multi-step chat turn and move the app through inactive -> background mid-flight.
    let chatTask = Task {
      await session.model.sendChatPrompt("Summarize pending inbox messages and tasks")
    }
    await slowChat.waitUntilStarted()
    session.enterInactive()
    await session.enterBackground()
    #expect(!session.foreground)
    #expect(session.backgrounded)
    #expect(session.model.connected)
    #expect(!session.model.sceneForeground)

    // Passive message read acknowledgements remain suppressed while backgrounded.
    if let incoming = session.model.resource(ReadQuery(.inbox)).items.first,
      let id = incoming["id"]?.string
    {
      await session.model.acknowledgeDisplayedMessage(incoming)
      #expect(session.model.resource(ReadQuery(.message, id: id)).value?["read_at"] == nil)
    }

    // Complete the chat while still in the background and verify it finishes as .completed (not .cancelled).
    await slowChat.releaseCompletion()
    await chatTask.value
    let finishedTurn = try #require(session.model.selectedChat?.turns.last)
    #expect(finishedTurn.state == .completed)
    #expect(finishedTurn.assistantReply.contains("Completed"))

    // Return to foreground seamlessly without losing connection or chat state.
    await session.activate()
    #expect(session.foreground)
    #expect(!session.backgrounded)
    #expect(session.model.connected)
    #expect(session.model.sceneForeground)
    #expect(session.model.selectedChat?.turns.last?.state == .completed)

    // Verify Gemini model client accepts > 512 KiB prompts and configures 65,536 maxOutputTokens.
    let recorder = InterceptingURLProtocol.shared
    recorder.reset()
    let urlConfig = URLSessionConfiguration.ephemeral
    urlConfig.protocolClasses = [InterceptingURLProtocol.self]
    let geminiClient = MobileChatModelClient(
      credentialStore: credStore, urlSession: URLSession(configuration: urlConfig))
    let largePrompt = String(repeating: "G", count: 700 * 1024)
    let geminiProvider = ChatProviderOption(
      id: "gemini", version: "https",
      path: "https://generativelanguage.googleapis.com/v1beta",
      authentication: "authenticated", models: ["gemini-2.5-pro"])
    let geminiReply = try await geminiClient.complete(
      prompt: largePrompt, provider: geminiProvider, model: "gemini-2.5-pro", timeout: 30)
    #expect(geminiReply.contains("Gemini large prompt ok"))
    #expect(recorder.lastBodySize > 700 * 1024)
    #expect(recorder.lastBodyText.contains("\"maxOutputTokens\":65536"))

    await session.close()
    try FileManager.default.removeItem(at: root)
  }

  @Test
  func liveScreenAutoRefreshesOnExternalUpdatesWithoutLeavingPage() async throws {
    let root = try fixtureDirectory()
    let preview = PreviewCLI()
    let session = MobileSession(preview: true, root: root, client: preview)
    await session.activate()
    session.navigation.tab = .tasks
    session.navigation.taskMine = false
    let listQuery = session.navigation.taskQuery(actorID: session.model.actor?.id)
    session.navigation[path: .tasks] = [.task(PreviewIDs.task, list: listQuery)]
    await session.show(session.navigation.screen(model: session.model))

    for _ in 0..<50 where !session.model.observingReady {
      try await Task.sleep(for: .milliseconds(20))
    }
    #expect(session.model.observingReady)

    let detailQuery = ReadQuery(.task, id: PreviewIDs.task)
    let rev = try #require(session.model.resource(detailQuery).value?["revision"]?.integer)
    _ = try await preview.mutate(
      Mutation(
        .taskChange, target: PreviewIDs.task,
        body: .object([
          "kind": .string("edit"),
          "title": .string("Live refreshed mobile task"),
          "reason": .string("External update while viewing task detail"),
        ]),
        revision: rev),
      operationID: "mobile_external_live_update")

    for _ in 0..<50
    where session.model.resource(detailQuery).value?["title"]?.string
      != "Live refreshed mobile task"
    {
      try await Task.sleep(for: .milliseconds(20))
    }
    #expect(
      session.model.resource(detailQuery).value?["title"]?.string == "Live refreshed mobile task")
    #expect(
      session.model.resource(listQuery).items.first(where: { $0.id == PreviewIDs.task })?["title"]?
        .string == "Live refreshed mobile task")

    await session.close()
    try FileManager.default.removeItem(at: root)
  }

  @Test
  func geminiDefaultsIncludeGemini4AndDiscoveredModelsPersistAcrossReload() async throws {
    let defaults = MobileChatModelClient.defaultModels(for: "gemini")
    #expect(defaults.contains("gemini-2.5-pro"))
    #expect(defaults.contains("gemini-4-carbon"))
    #expect(defaults.contains("gemini-4-neon"))

    let credStore = InMemoryMobileChatCredentialStore()
    try credStore.save(
      MobileChatProviderConfig(
        providerID: "gemini",
        apiKey: "AIzaSyMobileFixtureKey12345",
        discoveredModels: ["gemini-4-carbon-high", "gemini-4-carbon"]))
    let client = MobileChatModelClient(credentialStore: credStore)
    let options = await client.discoverProviders(
      cli: PreviewCLI(), settings: .init(executable: "/embedded"))
    let gemini = try #require(options.first { $0.id == "gemini" })
    #expect(gemini.ready)
    #expect(gemini.models.first == "gemini-4-carbon-high")
    #expect(gemini.models.contains("gemini-4-carbon"))
    #expect(gemini.models.contains("gemini-2.5-pro"))

    // Verify MobileChatModelClient separates static contract into systemInstruction / cached system blocks.
    let recorder = InterceptingURLProtocol.shared
    let urlConfig = URLSessionConfiguration.ephemeral
    urlConfig.protocolClasses = [InterceptingURLProtocol.self]
    let interceptedClient = MobileChatModelClient(
      credentialStore: credStore, urlSession: URLSession(configuration: urlConfig))
    let structuredPrompt =
      "FDN_FOUNDER_CHAT_CONTRACT\nStatic rules\n\nCURRENT_UI_CONTEXT_JSON\n{\"section\":\"chat\"}\n\nCURRENT_FOUNDER_REQUEST\nCheck status"
    recorder.reset()
    _ = try await interceptedClient.complete(
      prompt: structuredPrompt, provider: gemini, model: "gemini-4-carbon-high", timeout: 15)
    #expect(recorder.lastFullBodyText.contains("\"systemInstruction\""))
    #expect(recorder.lastFullBodyText.contains("FDN_FOUNDER_CHAT_CONTRACT"))

    try credStore.save(
      MobileChatProviderConfig(providerID: "anthropic", apiKey: "sk-ant-fixture"))
    let anthropicOptions = await interceptedClient.discoverProviders(
      cli: PreviewCLI(), settings: .init(executable: "/embedded"))
    let anthropic = try #require(anthropicOptions.first { $0.id == "anthropic" })
    recorder.reset()
    _ = try await interceptedClient.complete(
      prompt: structuredPrompt, provider: anthropic, model: "claude-sonnet-4-20250514", timeout: 15)
    #expect(recorder.lastFullBodyText.contains("\"cache_control\":{\"type\":\"ephemeral\"}"))
  }

  @Test
  func
    noteDraftPreservesBasisAcrossConflictAndRelaunchPublishesAgainstThreeAndRejectsInterveningEdit()
    async throws
  {
    let fixtureRoot = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: fixtureRoot) }
    let appRoot = fixtureRoot.appendingPathComponent("AppRoot", isDirectory: true)
    let noteCLI = PreviewFixtureNoteCLI(directory: fixtureRoot)
    try writeFixtureNotes(
      [
        "company:": makeFixtureNote(
          scope: "company", targetID: "", revision: 1, content: "Revision 1 baseline note"),
        "project:\(PreviewIDs.project)": makeFixtureNote(
          scope: "project", targetID: PreviewIDs.project, revision: 1,
          content: "Project revision 1 baseline"),
      ],
      in: fixtureRoot)

    // 1. Open revision 1 note, save a revision 1 draft, advance server to 2, and trigger conflict.
    let session1 = MobileSession(preview: true, root: appRoot, client: noteCLI)
    await session1.activate()
    let companyQuery = ReadQuery(.note, scope: "company")
    await session1.model.load(companyQuery)
    let rev1Note = try #require(session1.model.resource(companyQuery).value)
    #expect(rev1Note["revision"]?.integer == 1)

    let editor1 = PhoneEditorState(
      session: session1,
      request: EditorRequest(.note, target: "note_company", basis: rev1Note))
    await editor1.restore()
    #expect(editor1.loaded)
    #expect(!editor1.restored)
    #expect(!editor1.needsNoteReconciliation)
    #expect(editor1.savedNoteBasisRevision == 1)
    #expect(editor1.canPublish())

    editor1.draft.body = "Author draft saved from revision 1"
    editor1.draft.reason = "Drafted on revision 1"
    try await editor1.persist()

    _ = try await noteCLI.mutate(
      Mutation(
        .noteSet,
        body: .object([
          "scope": .string("company"),
          "content": .string("Concurrent revision 2 note"),
          "reason": .string("External advance to 2"),
        ]),
        revision: 1),
      operationID: "advance_company_to_2")

    let conflictOn2 = await editor1.publish()
    #expect(!conflictOn2)
    #expect(editor1.needsNoteReconciliation)
    #expect(!editor1.canPublish())
    #expect(editor1.failure?.contains("revision changed") == true)
    #expect(editor1.savedNoteBasisRevision == 1)
    #expect(editor1.savedNoteBasisContent == "Revision 1 baseline note")
    #expect(editor1.currentNoteRevision == 2)
    #expect(editor1.currentNoteContent == "Concurrent revision 2 note")
    #expect(editor1.draft.body == "Author draft saved from revision 1")

    // 2. Advance note to 3, tear down & relaunch a fresh MobileSession, and reopen editor on rev 3.
    _ = try await noteCLI.mutate(
      Mutation(
        .noteSet,
        body: .object([
          "scope": .string("company"),
          "content": .string("Concurrent revision 3 note"),
          "reason": .string("External advance to 3"),
        ]),
        revision: 2),
      operationID: "advance_company_to_3")

    editor1.teardown()
    await session1.close()

    let session2 = MobileSession(preview: true, root: appRoot, client: noteCLI)
    await session2.activate()
    await session2.model.load(companyQuery)
    let rev3Note = try #require(session2.model.resource(companyQuery).value)
    #expect(rev3Note["revision"]?.integer == 3)

    let editor2 = PhoneEditorState(
      session: session2,
      request: EditorRequest(.note, target: "note_company", basis: rev3Note))
    await editor2.restore()

    // Verify both texts are preserved and silent overwrite onto revision 3 is blocked.
    #expect(editor2.loaded)
    #expect(editor2.restored)
    #expect(editor2.needsNoteReconciliation)
    #expect(!editor2.hasUnknownNoteBasis)
    #expect(!editor2.canPublish())
    #expect(editor2.activeRequest.reviewedRevision == 1)
    #expect(editor2.savedNoteBasisRevision == 1)
    #expect(editor2.savedNoteBasisContent == "Revision 1 baseline note")
    #expect(editor2.currentNoteRevision == 3)
    #expect(editor2.currentNoteContent == "Concurrent revision 3 note")
    #expect(editor2.draft.body == "Author draft saved from revision 1")

    let blockedBeforeReconcile = await editor2.publish()
    #expect(!blockedBeforeReconcile)
    let unchangedRev3 = try await noteCLI.query(companyQuery).data
    #expect(unchangedRev3["revision"]?.integer == 3)
    #expect(unchangedRev3["content"]?.string == "Concurrent revision 3 note")

    // 3. Explicitly reconcile changes and publish against revision 3.
    editor2.draft.body = "Concurrent revision 3 note\n\nAuthor draft saved from revision 1"
    editor2.draft.reason = "Reconciled revision 1 draft with revision 3"
    let reconciledWith3 = await editor2.reconcileWithCurrentNote(expectedRevision: 3)
    #expect(reconciledWith3)
    #expect(!editor2.needsNoteReconciliation)
    #expect(editor2.currentNote == nil)
    #expect(editor2.activeRequest.reviewedRevision == 3)
    #expect(editor2.canPublish())

    let publishedAgainst3 = await editor2.publish()
    #expect(publishedAgainst3)
    let rev4Note = try await noteCLI.query(companyQuery).data
    #expect(rev4Note["revision"]?.integer == 4)
    #expect(
      rev4Note["content"]?.string
        == "Concurrent revision 3 note\n\nAuthor draft saved from revision 1")
    let binding2 = try #require(session2.model.binding)
    #expect(
      try await session2.model.privateStore.draft(key: editor2.draftKey, binding: binding2) == nil)
    editor2.teardown()

    // 4. Verify rejecting another intervening edit after explicit reconciliation onto revision 3.
    let projectQuery = ReadQuery(.note, id: PreviewIDs.project, scope: "project")
    await session2.model.load(projectQuery)
    let projRev1 = try #require(session2.model.resource(projectQuery).value)
    let projEditor1 = PhoneEditorState(
      session: session2,
      request: EditorRequest(.note, target: "note_\(PreviewIDs.project)", basis: projRev1))
    await projEditor1.restore()
    projEditor1.draft.body = "Project draft from rev 1"
    projEditor1.draft.reason = "Project note draft"
    _ = try await noteCLI.mutate(
      Mutation(
        .noteSet,
        body: .object([
          "scope": .string("project"),
          "target_id": .string(PreviewIDs.project),
          "content": .string("Project rev 2"),
          "reason": .string("Advance project to 2"),
        ]),
        revision: 1),
      operationID: "advance_project_to_2")
    #expect(!(await projEditor1.publish()))
    #expect(projEditor1.needsNoteReconciliation)
    _ = try await noteCLI.mutate(
      Mutation(
        .noteSet,
        body: .object([
          "scope": .string("project"),
          "target_id": .string(PreviewIDs.project),
          "content": .string("Project rev 3"),
          "reason": .string("Advance project to 3"),
        ]),
        revision: 2),
      operationID: "advance_project_to_3")
    projEditor1.teardown()
    await session2.close()

    let session3 = MobileSession(preview: true, root: appRoot, client: noteCLI)
    await session3.activate()
    await session3.model.load(projectQuery)
    let projRev3 = try #require(session3.model.resource(projectQuery).value)
    let projEditor2 = PhoneEditorState(
      session: session3,
      request: EditorRequest(.note, target: "note_\(PreviewIDs.project)", basis: projRev3))
    await projEditor2.restore()
    #expect(projEditor2.needsNoteReconciliation)
    #expect(projEditor2.currentNoteRevision == 3)
    projEditor2.draft.body = "Project reconciled against 3"
    projEditor2.draft.reason = "Reconcile with 3"
    #expect(await projEditor2.reconcileWithCurrentNote(expectedRevision: 3))
    #expect(projEditor2.activeRequest.reviewedRevision == 3)
    #expect(projEditor2.canPublish())

    // Intervening edit advances server note from 3 to 4 before publish executes.
    _ = try await noteCLI.mutate(
      Mutation(
        .noteSet,
        body: .object([
          "scope": .string("project"),
          "target_id": .string(PreviewIDs.project),
          "content": .string("Project intervening rev 4"),
          "reason": .string("Intervening edit after reconcile"),
        ]),
        revision: 3),
      operationID: "intervening_project_to_4")

    let rejectedIntervening = await projEditor2.publish()
    #expect(!rejectedIntervening)
    #expect(projEditor2.needsNoteReconciliation)
    #expect(!projEditor2.canPublish())
    #expect(projEditor2.savedNoteBasisRevision == 3)
    #expect(projEditor2.currentNoteRevision == 4)
    #expect(projEditor2.currentNoteContent == "Project intervening rev 4")
    #expect(projEditor2.draft.body == "Project reconciled against 3")
    #expect(
      (try await noteCLI.query(projectQuery).data)["content"]?.string == "Project intervening rev 4"
    )

    projEditor2.draft.body = "Project intervening rev 4 + reconciled draft"
    #expect(await projEditor2.reconcileWithCurrentNote(expectedRevision: 4))
    #expect(await projEditor2.publish())
    #expect((try await noteCLI.query(projectQuery).data)["revision"]?.integer == 5)

    projEditor2.teardown()
    await session3.close()
  }

  @Test
  func unknownBasisNoteDraftsPreserveBothTextsAndBlockSilentOverwriteUntilReconciled() async throws
  {
    let fixtureRoot = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: fixtureRoot) }
    let appRoot = fixtureRoot.appendingPathComponent("AppRoot", isDirectory: true)
    let noteCLI = PreviewFixtureNoteCLI(directory: fixtureRoot)
    try writeFixtureNotes(
      [
        "company:": makeFixtureNote(
          scope: "company", targetID: "", revision: 3, content: "Server company note at revision 3")
      ],
      in: fixtureRoot)

    let session1 = MobileSession(preview: true, root: appRoot, client: noteCLI)
    await session1.activate()
    let binding = try #require(session1.model.binding)
    let companyQuery = ReadQuery(.note, scope: "company")
    await session1.model.load(companyQuery)
    let rev3Note = try #require(session1.model.resource(companyQuery).value)
    let request = EditorRequest(.note, target: "note_company", basis: rev3Note)

    // Pre-populate a legacy unpinned EditorDraft (no request/basis envelope) in PrivateStore.
    var legacyDraft = EditorDraft(request: request, actorID: session1.model.actor?.id ?? "")
    legacyDraft.body = "Legacy draft with unknown basis revision"
    legacyDraft.reason = "Legacy offline edit"
    let legacyJSON = try JSONDecoder().decode(
      JSONValue.self, from: JSONEncoder().encode(legacyDraft))
    try await session1.model.privateStore.saveDraft(
      legacyJSON, key: request.draftKey, binding: binding)

    let editor = PhoneEditorState(session: session1, request: request)
    await editor.restore()
    #expect(editor.loaded)
    #expect(editor.restored)
    #expect(editor.needsNoteReconciliation)
    #expect(editor.hasUnknownNoteBasis)
    #expect(editor.savedNoteBasisRevision == nil)
    #expect(editor.activeRequest.reviewedRevision == nil)
    #expect(editor.currentNoteRevision == 3)
    #expect(editor.currentNoteContent == "Server company note at revision 3")
    #expect(editor.draft.body == "Legacy draft with unknown basis revision")
    #expect(!editor.canPublish())
    #expect(!(await editor.publish()))

    // Keeping and closing before reconciliation preserves the unknown-basis fence across relaunch.
    #expect(await editor.keepAndClose())
    editor.teardown()
    await session1.close()

    let session2 = MobileSession(preview: true, root: appRoot, client: noteCLI)
    await session2.activate()
    await session2.model.load(companyQuery)
    let reopened = PhoneEditorState(session: session2, request: request)
    await reopened.restore()
    #expect(reopened.needsNoteReconciliation)
    #expect(reopened.hasUnknownNoteBasis)
    #expect(reopened.savedNoteBasisRevision == nil)
    #expect(reopened.currentNoteRevision == 3)
    #expect(reopened.draft.body == "Legacy draft with unknown basis revision")
    #expect(!reopened.canPublish())

    // Also verify opening a nil-basis note EditorRequest directly blocks silent overwrite.
    let nilBasisEditor = PhoneEditorState(
      session: session2, request: EditorRequest(.note, target: "note_company", basis: nil))
    await nilBasisEditor.restore()
    #expect(nilBasisEditor.needsNoteReconciliation)
    #expect(nilBasisEditor.hasUnknownNoteBasis)
    #expect(nilBasisEditor.currentNoteRevision == 3)
    #expect(!nilBasisEditor.canPublish())
    nilBasisEditor.teardown()

    // Explicit reconciliation adopts revision 3 and permits publishing.
    reopened.draft.body = "Server company note at revision 3\n\nReconciled legacy draft"
    #expect(await reopened.reconcileWithCurrentNote(expectedRevision: 3))
    #expect(!reopened.needsNoteReconciliation)
    #expect(!reopened.hasUnknownNoteBasis)
    #expect(reopened.activeRequest.reviewedRevision == 3)
    #expect(reopened.canPublish())
    #expect(await reopened.publish())
    #expect((try await noteCLI.query(companyQuery).data)["revision"]?.integer == 4)

    reopened.teardown()
    await session2.close()
  }

  @Test
  func unchangedBasisNoteDraftRestoresCleanlyAndPublishesWithoutFalseConflict() async throws {
    let fixtureRoot = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: fixtureRoot) }
    let appRoot = fixtureRoot.appendingPathComponent("AppRoot", isDirectory: true)
    let noteCLI = PreviewFixtureNoteCLI(directory: fixtureRoot)
    try writeFixtureNotes(
      [
        "company:": makeFixtureNote(
          scope: "company", targetID: "", revision: 3, content: "Stable revision 3 note")
      ],
      in: fixtureRoot)

    let session1 = MobileSession(preview: true, root: appRoot, client: noteCLI)
    await session1.activate()
    let companyQuery = ReadQuery(.note, scope: "company")
    await session1.model.load(companyQuery)
    let rev3Note = try #require(session1.model.resource(companyQuery).value)

    let editor1 = PhoneEditorState(
      session: session1,
      request: EditorRequest(.note, target: "note_company", basis: rev3Note))
    await editor1.restore()
    editor1.draft.body = "Stable revision 3 note with local additions"
    editor1.draft.reason = "Continue editing unchanged revision 3"
    #expect(await editor1.keepAndClose())
    editor1.teardown()
    await session1.close()

    // Relaunch without advancing the server note revision.
    let session2 = MobileSession(preview: true, root: appRoot, client: noteCLI)
    await session2.activate()
    await session2.model.load(companyQuery)
    let reloadedRev3 = try #require(session2.model.resource(companyQuery).value)
    let editor2 = PhoneEditorState(
      session: session2,
      request: EditorRequest(.note, target: "note_company", basis: reloadedRev3))
    await editor2.restore()

    #expect(editor2.loaded)
    #expect(editor2.restored)
    #expect(!editor2.needsNoteReconciliation)
    #expect(!editor2.hasUnknownNoteBasis)
    #expect(editor2.currentNote == nil)
    #expect(editor2.savedNoteBasisRevision == 3)
    #expect(editor2.activeRequest.reviewedRevision == 3)
    #expect(editor2.draft.body == "Stable revision 3 note with local additions")
    #expect(editor2.draft.reason == "Continue editing unchanged revision 3")
    #expect(editor2.canPublish())
    #expect(await editor2.publish())

    let rev4 = try await noteCLI.query(companyQuery).data
    #expect(rev4["revision"]?.integer == 4)
    #expect(rev4["content"]?.string == "Stable revision 3 note with local additions")
    let binding2 = try #require(session2.model.binding)
    #expect(
      try await session2.model.privateStore.draft(key: editor2.draftKey, binding: binding2) == nil)

    editor2.teardown()
    await session2.close()
  }

  @Test
  func staleReconciliationConfirmationIsRejectedWhenConcurrentRefreshAdvancesNoteDuringAutosave()
    async throws
  {
    let fixtureRoot = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: fixtureRoot) }
    let appRoot = fixtureRoot.appendingPathComponent("AppRoot", isDirectory: true)
    let gatedCLI = GatedNoteRefreshCLI(directory: fixtureRoot)
    try writeFixtureNotes(
      [
        "company:": makeFixtureNote(
          scope: "company", targetID: "", revision: 1, content: "Revision 1 baseline")
      ],
      in: fixtureRoot)

    let companyQuery = ReadQuery(.note, scope: "company")
    let session1 = MobileSession(preview: true, root: appRoot, client: gatedCLI)
    await session1.activate()
    await session1.model.load(companyQuery)
    let rev1Note = try #require(session1.model.resource(companyQuery).value)
    let editor1 = PhoneEditorState(
      session: session1,
      request: EditorRequest(.note, target: "note_company", basis: rev1Note))
    await editor1.restore()
    editor1.draft.body = "Author revision 1 draft"
    editor1.draft.reason = "Drafted on revision 1"
    try await editor1.persist()
    editor1.teardown()
    await session1.close()

    for (nextRev, expectedRev) in [(Int64(2), Int64(1)), (Int64(3), Int64(2))] {
      _ = try await gatedCLI.mutate(
        Mutation(
          .noteSet,
          body: .object([
            "scope": .string("company"),
            "content": .string("Concurrent revision \(nextRev) note"),
            "reason": .string("Advance company note to \(nextRev)"),
          ]),
          revision: expectedRev),
        operationID: "advance_company_to_\(nextRev)")
    }

    let session2 = MobileSession(preview: true, root: appRoot, client: gatedCLI)
    await session2.activate()
    let binding = try #require(session2.model.binding)
    await session2.model.load(companyQuery)
    let rev3Note = try #require(session2.model.resource(companyQuery).value)
    let editor = PhoneEditorState(
      session: session2,
      request: EditorRequest(.note, target: "note_company", basis: rev3Note))
    await editor.restore()
    #expect(editor.needsNoteReconciliation)
    #expect(editor.savedNoteBasisRevision == 1)
    #expect(editor.currentNoteRevision == 3)
    #expect(!editor.canPublish())

    // 1. Capture displayed revision 3 (as the button closure does) while an autosave write is in flight,
    //    then complete a concurrent refresh to revision 4 before joinAutosave() returns.
    let displayedRevision = try #require(editor.currentNoteRevision)
    #expect(displayedRevision == 3)
    let autosaveGate = AutosaveGate()
    editor.autosavePersistGate = { await autosaveGate.waitAtGate() }
    editor.draft.body = "Author draft merged after reviewing revision 3"
    editor.draft.reason = "Reconcile against revision 3"
    editor.scheduleAutosave(delay: .zero)
    await autosaveGate.waitUntilEntered()

    let confirmRev3Task = Task {
      await editor.reconcileWithCurrentNote(expectedRevision: displayedRevision)
    }

    _ = try await gatedCLI.mutate(
      Mutation(
        .noteSet,
        body: .object([
          "scope": .string("company"),
          "content": .string("Unreviewed concurrent revision 4 note"),
          "reason": .string("Concurrent advance to 4 during autosave"),
        ]),
        revision: 3),
      operationID: "advance_company_to_4_during_autosave")
    await editor.refreshCurrentNote()
    #expect(editor.currentNoteRevision == 4)

    editor.autosavePersistGate = nil
    autosaveGate.release()
    let staleRev3Accepted = await confirmRev3Task.value
    #expect(!staleRev3Accepted)
    #expect(editor.needsNoteReconciliation)
    #expect(!editor.canPublish())
    #expect(editor.activeRequest.reviewedRevision == 1)
    #expect(editor.savedNoteBasisRevision == 1)
    #expect(editor.currentNoteRevision == 4)
    #expect(editor.currentNoteContent == "Unreviewed concurrent revision 4 note")
    #expect(editor.draft.body == "Author draft merged after reviewing revision 3")
    #expect(editor.failure?.contains("revision 4") == true)
    #expect(!(await editor.publish()))
    #expect((try await gatedCLI.query(companyQuery).data)["revision"]?.integer == 4)

    let savedOnDisk = try #require(
      try await session2.model.privateStore.draft(key: editor.draftKey, binding: binding))
    let decodedOnDisk = try PhoneEditorState.decodeSavedDraft(
      savedOnDisk, matching: editor.initialRequest)
    #expect(decodedOnDisk.fields.body == "Author draft merged after reviewing revision 3")
    #expect(decodedOnDisk.savedBasis?["revision"]?.integer == 1)

    // 2. Also verify a refresh already in flight when revision-4 confirmation starts rejects stale confirmation
    //    once the refresh returns revision 5.
    _ = try await gatedCLI.mutate(
      Mutation(
        .noteSet,
        body: .object([
          "scope": .string("company"),
          "content": .string("Unreviewed concurrent revision 5 note"),
          "reason": .string("Concurrent advance to 5 during refresh"),
        ]),
        revision: 4),
      operationID: "advance_company_to_5_during_refresh")

    await gatedCLI.armNextNoteQueryGate()
    let inFlightRefresh = Task { await editor.refreshCurrentNote() }
    await gatedCLI.waitUntilNoteQueryStarted()
    #expect(editor.currentNoteRevision == 4)
    #expect(editor.refreshingCurrentNote)
    #expect(!editor.canPublish())

    let confirmRev4DuringRefresh = Task {
      await editor.reconcileWithCurrentNote(expectedRevision: 4)
    }
    await gatedCLI.releaseNoteQuery()
    await inFlightRefresh.value
    let staleRev4Accepted = await confirmRev4DuringRefresh.value
    #expect(!staleRev4Accepted)
    #expect(!editor.refreshingCurrentNote)
    #expect(editor.needsNoteReconciliation)
    #expect(!editor.canPublish())
    #expect(editor.activeRequest.reviewedRevision == 1)
    #expect(editor.currentNoteRevision == 5)
    #expect(editor.currentNoteContent == "Unreviewed concurrent revision 5 note")
    #expect(editor.draft.body == "Author draft merged after reviewing revision 3")
    #expect(editor.failure?.contains("revision 5") == true)
    #expect(!(await editor.publish()))

    // 3. Reviewing and confirming the newly displayed revision 5 adopts basis 5 and publishes revision 6.
    editor.draft.body = "Author draft reconciled after reviewing revision 5"
    editor.draft.reason = "Reconciled with revision 5"
    #expect(await editor.reconcileWithCurrentNote(expectedRevision: 5))
    #expect(!editor.needsNoteReconciliation)
    #expect(editor.currentNote == nil)
    #expect(editor.activeRequest.reviewedRevision == 5)
    #expect(editor.canPublish())
    #expect(await editor.publish())

    let rev6Note = try await gatedCLI.query(companyQuery).data
    #expect(rev6Note["revision"]?.integer == 6)
    #expect(rev6Note["content"]?.string == "Author draft reconciled after reviewing revision 5")
    #expect(
      try await session2.model.privateStore.draft(key: editor.draftKey, binding: binding) == nil)

    editor.teardown()
    await session2.close()
  }

  @Test
  func responsibilityCreateEditorShowsUnavailableExplanationDisablesPublishAndNeverDispatches()
    async throws
  {
    let root = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let recorder = RecordingMutationCLI()
    let session = MobileSession(preview: true, root: root, client: recorder)
    await session.activate()
    #expect(session.foreground)
    #expect(session.model.connected)
    #expect(session.manualAvailable)
    let binding = try #require(session.model.binding)

    let createRequest = EditorRequest(
      .responsibilityCreate,
      target: PreviewIDs.project + PreviewIDs.atlas,
      basis: .object([
        "project_id": .string(PreviewIDs.project),
        "owner_id": .string(PreviewIDs.atlas),
      ]))
    let state = PhoneEditorState(session: session, request: createRequest)
    state.draft.title = "Nightly simulator check"
    state.draft.body = "Verify mobile simulator builds against current macOS main."
    #expect(try state.draft.mutation(for: createRequest).kind == .responsibilitySet)

    #expect(state.isUnavailableOnPhone)
    #expect(state.unavailableReason == .responsibility)
    #expect(
      state.unavailableExplanation
        == "Responsibility controls are unavailable on this foreground phone.")
    #if os(iOS)
      #expect(
        PhoneEditor.unavailableExplanation(for: .responsibilityCreate)
          == state.unavailableExplanation)
      _ = PhoneEditor(session: session, request: createRequest)
    #endif
    #expect(!state.modeAndIdentityPermitPublish())
    #expect(!state.canPublish())
    #expect(state.isPublishDisabled())

    await state.restore()
    #expect(state.loaded)
    #expect(!state.dirty)
    #expect(!state.modeAndIdentityPermitPublish())
    #expect(!state.canPublish())
    #expect(state.isPublishDisabled())

    var prepareCalled = false
    let published = await state.publish { prepareCalled = true }
    #expect(!published)
    #expect(!prepareCalled)
    #expect(state.failure == state.unavailableExplanation)
    #expect(await recorder.dispatchedMutations().isEmpty)
    #expect(session.model.proposals.isEmpty)
    #expect(session.model.unresolved.isEmpty)
    #expect(
      try await session.model.privateStore.draft(key: state.draftKey, binding: binding) == nil)

    state.teardown()
    await session.close()
  }

  @Test
  func responsibilityEditEditorShowsUnavailableExplanationDisablesPublishAndNeverDispatches()
    async throws
  {
    let root = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let recorder = RecordingMutationCLI()
    let session = MobileSession(preview: true, root: root, client: recorder)
    await session.activate()
    #expect(session.foreground)
    #expect(session.model.connected)
    #expect(session.manualAvailable)
    let binding = try #require(session.model.binding)

    let responsibilityID = "responsibility_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    let existing = try await recorder.query(ReadQuery(.responsibility, id: responsibilityID)).data
    let editRequest = EditorRequest(.responsibilityEdit, target: responsibilityID, basis: existing)
    let state = PhoneEditorState(session: session, request: editRequest)
    state.draft.title = "Updated responsibility title"
    state.draft.body = "Updated instructions from fixture."
    #expect(try state.draft.mutation(for: editRequest).kind == .responsibilitySet)

    #expect(state.isUnavailableOnPhone)
    #expect(state.unavailableReason == .responsibility)
    #expect(
      state.unavailableExplanation
        == "Responsibility controls are unavailable on this foreground phone.")
    #if os(iOS)
      #expect(
        PhoneEditor.unavailableExplanation(for: .responsibilityEdit)
          == state.unavailableExplanation)
      _ = PhoneEditor(session: session, request: editRequest)
    #endif
    #expect(!state.modeAndIdentityPermitPublish())
    #expect(!state.canPublish())
    #expect(state.isPublishDisabled())

    await state.restore()
    #expect(state.loaded)
    #expect(!state.dirty)
    #expect(!state.modeAndIdentityPermitPublish())
    #expect(!state.canPublish())
    #expect(state.isPublishDisabled())

    var prepareCalled = false
    let published = await state.publish { prepareCalled = true }
    #expect(!published)
    #expect(!prepareCalled)
    #expect(state.failure == state.unavailableExplanation)
    #expect(await recorder.dispatchedMutations().isEmpty)
    #expect(session.model.proposals.isEmpty)
    #expect(session.model.unresolved.isEmpty)
    #expect(
      try await session.model.privateStore.draft(key: state.draftKey, binding: binding) == nil)

    state.teardown()
    await session.close()
  }

  @Test
  func workspaceEditorsRetainUnavailableRestrictionsWhileSupportedPhoneEditorStillPublishes()
    async throws
  {
    let root = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let recorder = RecordingMutationCLI()
    let session = MobileSession(preview: true, root: root, client: recorder)
    await session.activate()
    #expect(session.manualAvailable)
    let binding = try #require(session.model.binding)
    let taskRecord = try await recorder.query(ReadQuery(.task, id: PreviewIDs.task)).data
    let workspaceRef = "workspace_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

    let workspaceRequests: [(EditorRequest, (inout EditorDraft) -> Void)] = [
      (
        EditorRequest(.taskWorkspace, target: PreviewIDs.task, basis: taskRecord),
        { draft in
          draft.body = workspaceRef
          draft.reason = "Override workspace in fixture"
        }
      ),
      (
        EditorRequest(.workspaceBind),
        { draft in
          draft.body = "/tmp/foundation-fixture-workspace"
          draft.allowTools = true
        }
      ),
      (EditorRequest(.workspaceEnable, target: workspaceRef), { _ in }),
      (EditorRequest(.workspaceDisable, target: workspaceRef), { _ in }),
    ]

    for (request, populate) in workspaceRequests {
      let state = PhoneEditorState(session: session, request: request)
      populate(&state.draft)
      _ = try state.draft.mutation(for: request)

      #expect(state.isUnavailableOnPhone)
      #expect(state.unavailableReason == .desktopWorkspace)
      #expect(
        state.unavailableExplanation
          == "Desktop workspace/provider controls are unavailable on this foreground phone.")
      #if os(iOS)
        #expect(
          PhoneEditor.unavailableExplanation(for: request.kind) == state.unavailableExplanation)
        _ = PhoneEditor(session: session, request: request)
      #endif
      #expect(!state.modeAndIdentityPermitPublish())
      #expect(!state.canPublish())
      #expect(state.isPublishDisabled())

      await state.restore()
      #expect(state.loaded)
      #expect(!state.canPublish())
      #expect(state.isPublishDisabled())

      var prepareCalled = false
      let published = await state.publish { prepareCalled = true }
      #expect(!published)
      #expect(!prepareCalled)
      #expect(state.failure == state.unavailableExplanation)
      #expect(
        try await session.model.privateStore.draft(key: state.draftKey, binding: binding) == nil)
      state.teardown()
    }

    #expect(await recorder.dispatchedMutations().isEmpty)
    #expect(session.model.proposals.isEmpty)

    let commentRequest = EditorRequest(.comment, target: PreviewIDs.task, basis: taskRecord)
    let commentEditor = PhoneEditorState(session: session, request: commentRequest)
    #expect(!commentEditor.isUnavailableOnPhone)
    #expect(commentEditor.unavailableReason == nil)
    #expect(commentEditor.unavailableExplanation == nil)
    #if os(iOS)
      #expect(PhoneEditor.unavailableExplanation(for: .comment) == nil)
      _ = PhoneEditor(session: session, request: commentRequest)
    #endif
    #expect(commentEditor.isPublishDisabled())

    await commentEditor.restore()
    #expect(commentEditor.loaded)
    #expect(commentEditor.canPublish())
    #expect(!commentEditor.isPublishDisabled())

    commentEditor.draft.body = "Supported phone comment still publishes cleanly."
    let commentPublished = await commentEditor.publish()
    #expect(commentPublished)
    #expect(commentEditor.failure == nil)
    let mutations = await recorder.dispatchedMutations()
    #expect(mutations.count == 1)
    #expect(mutations.first?.kind == .commentAdd)
    #expect(mutations.first?.target == PreviewIDs.task)
    #expect(session.model.proposals.count == 1)
    #expect(session.model.proposals.first?.state == .accepted)
    #expect(
      try await session.model.privateStore.draft(key: commentEditor.draftKey, binding: binding)
        == nil)

    commentEditor.teardown()
    await session.close()
  }

  @Test
  func interruptedTransferPresentationDistinguishesSameNameDirectionsAndRedactsPathsAndCredentials()
    throws
  {
    let binding = try IdentityBinding(TransferRecoveryFixtureCLI.identityJSON())
    let settings = ConnectionSettings(
      executable: "/embedded/FoundationRuntime",
      configuration: "/tmp/runtime/config.json")

    let sameNameUpload = try TransferRecoveryFixtureCLI.makeJournal(
      id: "ui_11111111-1111-1111-1111-111111111111",
      binding: binding,
      settings: settings,
      direction: "upload",
      declaration: .object(["name": .string("/Users/alice/Private/quarterly-report.pdf")]),
      source: "source_ui_11111111-1111-1111-1111-111111111111",
      failure:
        "Chunk upload failed for /Users/alice/.foundation/workspaces/secret/source_ui_11111111-1111-1111-1111-111111111111 with Authorization: Bearer sk-live-secret1234567890abcdef and password=hunter2pass"
    )
    let sameNameDownload = try TransferRecoveryFixtureCLI.makeJournal(
      id: "ui_22222222-2222-2222-2222-222222222222",
      binding: binding,
      settings: settings,
      direction: "download",
      declaration: .object(["name": .string("quarterly-report.pdf")]),
      file: .object(["name": .string("quarterly-report.pdf")]),
      failure:
        "Receipt rejected at /var/mobile/Containers/Data/Application/9F2A-SECRET/Library/Application Support/FoundationMobile/Drafts/file.bin via https://founder:topsecretpw@relay.fdn.local/v1/files?token=tok_998877&sig=abcd1234 --api-key AIzaSyTestKey1234567890123456"
    )
    let absentReasonDownload = try TransferRecoveryFixtureCLI.makeJournal(
      id: "ui_33333333-3333-3333-3333-333333333333",
      binding: binding,
      settings: settings,
      direction: "download",
      declaration: .object(["name": .string("field-notes.txt")]),
      failure: "   \n\t  "
    )
    let longName =
      "extremely_long_audit_artifact_filename_for_recovery_strip_wrapping_and_middle_truncation_verification_2026_final_v2.pdf"
    let longFailure =
      "Chunk receipt does not match the exact bytes/offset during HTTP/1.1 503 retry: "
      + String(repeating: "upstream gateway timed out while verifying chunk digest ", count: 6)
    let longUpload = try TransferRecoveryFixtureCLI.makeJournal(
      id: "ui_44444444-4444-4444-4444-444444444444",
      binding: binding,
      settings: settings,
      direction: "upload",
      declaration: .object(["name": .string(longName)]),
      failure: longFailure
    )
    var completedJournal = sameNameUpload
    completedJournal.complete = true

    let ordered = InterruptedTransferPresentation.sorted(
      journals: [
        sameNameDownload, completedJournal, longUpload, sameNameUpload, absentReasonDownload,
      ]
    )
    #expect(ordered.count == 4)
    // extremely_long_... comes first alphabetically, then field-notes.txt, then same-name upload before download.
    #expect(
      ordered.map(\.id) == [
        longUpload.id,
        absentReasonDownload.id,
        sameNameUpload.id,
        sameNameDownload.id,
      ])

    let uploadView = InterruptedTransferPresentation(journal: sameNameUpload)
    let downloadView = InterruptedTransferPresentation(journal: sameNameDownload)
    #expect(uploadView.direction == .upload)
    #expect(downloadView.direction == .download)
    #expect(uploadView.direction.badgeTitle == "Upload")
    #expect(downloadView.direction.badgeTitle == "Download")
    #expect(uploadView.fileName == "quarterly-report.pdf")
    #expect(downloadView.fileName == "quarterly-report.pdf")
    #expect(uploadView.reconcileAccessibilityLabel == "Reconcile upload for quarterly-report.pdf")
    #expect(
      downloadView.reconcileAccessibilityLabel == "Reconcile download for quarterly-report.pdf")
    #expect(uploadView.accessibilitySummaryLabel != downloadView.accessibilitySummaryLabel)
    #expect(
      uploadView.accessibilitySummaryLabel.hasPrefix("Interrupted upload, quarterly-report.pdf."))
    #expect(
      downloadView.accessibilitySummaryLabel.hasPrefix(
        "Interrupted download, quarterly-report.pdf."))

    for leaked in [
      "/Users", "alice", ".foundation", "source_ui_", "sk-live-secret", "hunter2pass",
      "/var/mobile", "9F2A-SECRET", "Application Support", "FoundationMobile", "file.bin",
      "relay.fdn.local", "topsecretpw", "tok_998877", "abcd1234", "AIzaSyTestKey",
    ] {
      #expect(!uploadView.reason.contains(leaked), "Leaked \(leaked) in: \(uploadView.reason)")
      #expect(!downloadView.reason.contains(leaked), "Leaked \(leaked) in: \(downloadView.reason)")
      #expect(!uploadView.accessibilitySummaryLabel.contains(leaked))
      #expect(!downloadView.accessibilitySummaryLabel.contains(leaked))
      #expect(!uploadView.fileName.contains(leaked))
    }
    #expect(
      uploadView.reason
        == InterruptedTransferPresentation.SafeReasonCategory.connectionOrRelay.rawValue)
    #expect(
      downloadView.reason
        == InterruptedTransferPresentation.SafeReasonCategory.verification.rawValue)

    let absentView = InterruptedTransferPresentation(journal: absentReasonDownload)
    #expect(!absentView.hasRecordedFailure)
    #expect(absentView.reason == InterruptedTransferPresentation.absentReasonFallback)
    #expect(
      absentView.accessibilitySummaryLabel
        == "Interrupted download, field-notes.txt. \(InterruptedTransferPresentation.absentReasonFallback)"
    )

    let longView = InterruptedTransferPresentation(journal: longUpload)
    #expect(longView.fileName.count <= InterruptedTransferPresentation.maxFileNameCharacters)
    #expect(longView.fileName.contains("…"))
    #expect(longView.fileName.hasSuffix(".pdf"))
    #expect(longView.reason.count <= InterruptedTransferPresentation.maxReasonCharacters)
    #expect(longView.reason.hasSuffix("…"))
    // Non-path slashes like bytes/offset and HTTP/1.1 must remain readable.
    #expect(longView.reason.contains("bytes/offset"))
    #expect(longView.reason.contains("HTTP/1.1"))
  }

  @Test
  func interruptedTransferPresentationHidesUnquotedSpacedPathsInStoredAndRetryFailures() throws {
    let binding = try IdentityBinding(TransferRecoveryFixtureCLI.identityJSON())
    let settings = ConnectionSettings(
      executable: "/embedded/FoundationRuntime",
      configuration: "/tmp/runtime/config.json")

    let storedSpacedCases:
      [(failure: String, expected: InterruptedTransferPresentation.SafeReasonCategory)] = [
        (
          "Interrupted at /Users/alice/Quarterly Plans/notes.txt",
          .fallback
        ),
        (
          "Open transfer file failed for /Users/alice/Quarterly Plans/Board Drafts/notes.txt: No such file or directory",
          .localFileUnavailable
        ),
        (
          "Permission denied while reading Quarterly Plans/notes.txt",
          .accessDenied
        ),
        (
          "Failed reading ~/Quarterly Plans/notes.txt",
          .fallback
        ),
        (
          #"Write error on C:\Users\Alice Smith\Quarterly Plans\notes.txt"#,
          .fallback
        ),
        (
          "The file “Quarterly Plans” couldn’t be opened because you don’t have permission to view it.",
          .accessDenied
        ),
        (
          "Folder ‘Quarterly Plans’ or `Board Drafts` not found in %2FUsers%2Falice%2FQuarterly%20Plans",
          .localFileUnavailable
        ),
      ]

    let forbiddenFragments = [
      "/Users", "alice", "Alice", "Smith", "Quarterly", "Plans", "Board", "Drafts",
      "notes.txt", "Plans/notes.txt", "C:\\", "~/",
    ]

    for (idx, item) in storedSpacedCases.enumerated() {
      let journal = try TransferRecoveryFixtureCLI.makeJournal(
        id: String(format: "ui_55555555-5555-5555-5555-%012d", idx + 1),
        binding: binding,
        settings: settings,
        direction: idx.isMultiple(of: 2) ? "upload" : "download",
        declaration: .object(["name": .string("summary-report.pdf")]),
        failure: item.failure
      )
      let presentation = InterruptedTransferPresentation(journal: journal)
      #expect(presentation.hasRecordedFailure)
      #expect(presentation.reason == item.expected.rawValue)
      for fragment in forbiddenFragments {
        #expect(
          !presentation.reason.contains(fragment),
          "Stored failure leaked \(fragment) in reason: \(presentation.reason)")
        #expect(
          !presentation.accessibilitySummaryLabel.contains(fragment),
          "Stored failure leaked \(fragment) in VoiceOver label: \(presentation.accessibilitySummaryLabel)"
        )
      }
    }

    // Verify retry errors (banner + row override + VoiceOver) hide unquoted spaced path suffixes too.
    let baseJournal = try TransferRecoveryFixtureCLI.makeJournal(
      id: "ui_66666666-6666-6666-6666-666666666666",
      binding: binding,
      settings: settings,
      direction: "upload",
      declaration: .object(["name": .string("summary-report.pdf")]),
      failure: nil
    )
    for (retryRaw, expectedCategory) in [
      (
        "Relay write failed for /private/var/mobile/Quarterly Plans/notes.txt with token=ghp_1234567890abcdef1234567890",
        InterruptedTransferPresentation.SafeReasonCategory.connectionOrRelay
      ),
      (
        "Unexpected failure at /private/var/mobile/Quarterly Plans/notes.txt",
        InterruptedTransferPresentation.SafeReasonCategory.fallback
      ),
    ] {
      let bannerText = InterruptedTransferPresentation.sanitizeErrorText(retryRaw)
      let retriedPresentation = InterruptedTransferPresentation(
        journal: baseJournal,
        retryFailureOverride: bannerText
      )
      #expect(bannerText == expectedCategory.rawValue)
      #expect(retriedPresentation.reason == expectedCategory.rawValue)
      for fragment in forbiddenFragments + ["/private/var", "ghp_1234567890"] {
        #expect(!bannerText.contains(fragment), "Banner leaked \(fragment): \(bannerText)")
        #expect(!retriedPresentation.reason.contains(fragment))
        #expect(!retriedPresentation.accessibilitySummaryLabel.contains(fragment))
      }
    }

    // Trailing-slash directory path or percent-encoded path in declaration name must not expose folder names.
    #expect(
      InterruptedTransferPresentation.sanitizeFileNameString("/Users/alice/Quarterly Plans/")
        == "Unnamed file")
    #expect(
      InterruptedTransferPresentation.sanitizeFileNameString(
        "%2FUsers%2Falice%2FQuarterly%20Plans%2Fnotes.txt")
        == "Unnamed file")
  }

  @Test
  func interruptedTransferPresentationHidesShortCredentialsWithoutPathsInStoredAndRetryFailures()
    throws
  {
    let binding = try IdentityBinding(TransferRecoveryFixtureCLI.identityJSON())
    let settings = ConnectionSettings(
      executable: "/embedded/FoundationRuntime",
      configuration: "/tmp/runtime/config.json")

    // Pure credential-only stored failures without paths, URLs, quotes, or file extensions.
    let storedCredentialCases:
      [(failure: String, expected: InterruptedTransferPresentation.SafeReasonCategory)] = [
        ("Relay rejected Bearer abc123", .connectionOrRelay),
        ("Relay rejected Bearer x", .connectionOrRelay),
        ("Unauthorized Bearer z9", .accessDenied),
        ("Rejected Bearer abc123", .fallback),
        ("Authorization: Bearer k", .fallback),
        ("Authorization x1", .fallback),
        ("Relay rejected Basic YTpi", .connectionOrRelay),
        ("Relay rejected Basic $9", .connectionOrRelay),
        ("Rejected Basic dXNlcjpwYXNz", .fallback),
        ("Authentication failed for password p1", .accessDenied),
        ("Relay rejected api key k9", .connectionOrRelay),
        ("Rejected token t1", .fallback),
        ("Rejected secret s9", .fallback),
        ("Rejected sk-123", .fallback),
        ("Rejected sk_live_9", .fallback),
        ("Rejected ghp_123", .fallback),
        ("Rejected tok_9", .fallback),
        ("Rejected ASIA1Z", .fallback),
        ("Rejected DPoP d1", .fallback),
      ]

    let forbiddenTokens = [
      "Bearer", "bearer", "abc123", "z9", "x1", "Basic", "YTpi", "$9", "dXNlcjpwYXNz",
      "password", "p1", "k9", "t1", "s9", "sk-123", "sk_live_9", "ghp_123", "tok_9",
      "ASIA1Z", "DPoP", "d1",
    ]

    for (idx, item) in storedCredentialCases.enumerated() {
      let direction = idx.isMultiple(of: 2) ? "upload" : "download"
      let journal = try TransferRecoveryFixtureCLI.makeJournal(
        id: String(format: "ui_77777777-7777-7777-7777-%012d", idx + 1),
        binding: binding,
        settings: settings,
        direction: direction,
        declaration: .object(["name": .string("summary-report.pdf")]),
        failure: item.failure
      )
      let presentation = InterruptedTransferPresentation(journal: journal)
      #expect(presentation.hasRecordedFailure)
      #expect(presentation.reason == item.expected.rawValue)
      let expectedPrefix =
        direction == "upload"
        ? "Interrupted upload, summary-report.pdf. "
        : "Interrupted download, summary-report.pdf. "
      #expect(presentation.accessibilitySummaryLabel == expectedPrefix + item.expected.rawValue)
      for token in forbiddenTokens {
        #expect(
          !presentation.reason.contains(token),
          "Stored credential failure leaked \(token) in reason: \(presentation.reason)")
        #expect(
          !presentation.accessibilitySummaryLabel.contains(token),
          "Stored credential failure leaked \(token) in VoiceOver label: \(presentation.accessibilitySummaryLabel)"
        )
      }
    }

    // Pure credential-only retry failures without paths or other redaction triggers (banner + row + VoiceOver).
    let baseJournal = try TransferRecoveryFixtureCLI.makeJournal(
      id: "ui_88888888-8888-8888-8888-888888888888",
      binding: binding,
      settings: settings,
      direction: "download",
      declaration: .object(["name": .string("summary-report.pdf")]),
      failure: nil
    )
    for (retryRaw, expectedCategory) in [
      (
        "Relay rejected Bearer abc123",
        InterruptedTransferPresentation.SafeReasonCategory.connectionOrRelay
      ),
      (
        "Unauthorized Bearer z9",
        InterruptedTransferPresentation.SafeReasonCategory.accessDenied
      ),
      (
        "Rejected Bearer abc123",
        InterruptedTransferPresentation.SafeReasonCategory.fallback
      ),
      (
        "Relay rejected Basic YTpi",
        InterruptedTransferPresentation.SafeReasonCategory.connectionOrRelay
      ),
    ] {
      let bannerText = InterruptedTransferPresentation.sanitizeErrorText(retryRaw)
      let retriedPresentation = InterruptedTransferPresentation(
        journal: baseJournal,
        retryFailureOverride: bannerText
      )
      #expect(bannerText == expectedCategory.rawValue)
      #expect(retriedPresentation.reason == expectedCategory.rawValue)
      #expect(
        retriedPresentation.accessibilitySummaryLabel
          == "Interrupted download, summary-report.pdf. \(expectedCategory.rawValue)")
      for token in forbiddenTokens {
        #expect(!bannerText.contains(token), "Retry banner leaked \(token): \(bannerText)")
        #expect(!retriedPresentation.reason.contains(token))
        #expect(!retriedPresentation.accessibilitySummaryLabel.contains(token))
      }
    }

    // Safe category outputs and normal non-secret diagnostics/filenames remain idempotent and readable.
    for category in InterruptedTransferPresentation.SafeReasonCategory.allCases {
      #expect(
        InterruptedTransferPresentation.sanitizeErrorText(category.rawValue) == category.rawValue)
      let resanitized = InterruptedTransferPresentation.sanitizeFailureReason(category.rawValue)
      #expect(resanitized.hasRecordedFailure)
      #expect(resanitized.text == category.rawValue)
    }
    #expect(
      InterruptedTransferPresentation.sanitizeFailureReason(
        "Transfer source does not identify retained private content."
      ).text == "Transfer source does not identify retained private content.")
    #expect(
      InterruptedTransferPresentation.sanitizeFileNameString("Basic Plan.pdf") == "Basic Plan.pdf")
    #expect(
      InterruptedTransferPresentation.sanitizeFullFileNameString("Basic Plan.pdf")
        == "Basic Plan.pdf")
    #expect(
      InterruptedTransferPresentation.sanitizeFileNameString("basic-overview.pdf")
        == "basic-overview.pdf")
    #expect(
      InterruptedTransferPresentation.sanitizeFileNameString("Basic demo") == "Unnamed file")
    #expect(
      InterruptedTransferPresentation.sanitizeFileNameString("Bearer abc123") == "Unnamed file")
  }

  @Test
  func
    interruptedTransferPresentationSubstitutesUnnamedFileForCredentialBearingDeclarationAndFileNames()
    throws
  {
    let binding = try IdentityBinding(TransferRecoveryFixtureCLI.identityJSON())
    let settings = ConnectionSettings(
      executable: "/embedded/FoundationRuntime",
      configuration: "/tmp/runtime/config.json")

    let syntheticCredentialNames = [
      "Basic demo",
      "Basic Demo",
      "basic demo",
      "Basic demo.pdf",
      "Basic YTpi",
      "Basic YTpi.pdf",
      "Basic:demo",
      "Basic=YTpi",
      "Basic%20demo",
      "Basic YWx/pY2U=",
      "/Users/alice/Basic demo/quarterly-report.pdf",
      #"C:\Users\alice\Bearer abc123\quarterly-report.pdf"#,
      "https://founder:topsecretpw@relay.fdn.local/v1/quarterly-report.pdf",
      "founder:topsecretpw@localhost",
      "Bearer abc123",
      "Bearer x",
      "bearer_demo.txt",
      "Negotiate demo9",
      "Negotiate: token2",
      "Digest realm=fdn",
      "Digest%20realm%3Dfdn",
      "Digest: demo9",
      "DPoP d1",
      "OAuth2 demo",
      "ApiKey k9",
      "api_key_demo.txt",
      "NTLM TlRMTVNTUA==",
      "AWS4-HMAC-SHA256 sig",
      "Authorization: Basic YTpi",
      "Authorization: Basic Plan.pdf",
      "Authorization x1",
      "password_export.txt",
      "secret_notes.pdf",
      "token_123.pdf",
      "sk-123.txt",
      "ghp_123.txt",
      String(repeating: "a", count: 52) + " Basic demo " + String(repeating: "b", count: 48)
        + ".pdf",
      String(repeating: "a", count: 105) + " Bearer z9.pdf",
    ]

    let forbiddenTokens = [
      "Basic", "basic demo", "demo", "YTpi", "YWx", "pY2U", "Bearer", "bearer_demo",
      "abc123", "Negotiate", "demo9", "token2", "Digest", "DPoP", "OAuth2", "ApiKey",
      "api_key_demo", "NTLM", "TlRMTVNTUA", "AWS4-HMAC-SHA256", "Authorization", "x1",
      "topsecretpw", "relay.fdn.local", "password_export", "secret_notes", "token_123",
      "sk-123", "ghp_123", "z9",
    ]

    for (idx, syntheticName) in syntheticCredentialNames.enumerated() {
      #expect(
        InterruptedTransferPresentation.sanitizeFullFileNameString(syntheticName) == "Unnamed file",
        "Expected Unnamed file full safe name for \(syntheticName)")
      #expect(
        InterruptedTransferPresentation.sanitizeFileNameString(syntheticName) == "Unnamed file",
        "Expected Unnamed file for \(syntheticName)")
      let sanitizedRecord = InterruptedTransferPresentation.redactedFileRecordForDisplay(
        .object([
          "id": .string("file_0123456789abcdef0123456789abcdef"),
          "name": .string(syntheticName),
          "media_type": .string("text/plain"),
          "size": .integer(12),
          "sha256": .string(String(repeating: "a", count: 64)),
        ]))
      #expect(sanitizedRecord["name"]?.string == "Unnamed file")

      // 1. Declaration metadata (upload journal without file object).
      let declarationJournal = try TransferRecoveryFixtureCLI.makeJournal(
        id: String(format: "ui_91000000-0000-0000-0000-%012d", idx + 1),
        binding: binding,
        settings: settings,
        direction: "upload",
        declaration: .object(["name": .string(syntheticName)]),
        failure: nil
      )
      let declarationView = InterruptedTransferPresentation(journal: declarationJournal)
      #expect(declarationView.fileName == "Unnamed file")
      #expect(
        declarationView.accessibilitySummaryLabel
          == "Interrupted upload, Unnamed file. \(InterruptedTransferPresentation.absentReasonFallback)"
      )
      #expect(declarationView.reconcileAccessibilityLabel == "Reconcile upload for Unnamed file")

      // 2. File metadata when declaration name is omitted or whitespace-only.
      let fileOnlyJournal = try TransferRecoveryFixtureCLI.makeJournal(
        id: String(format: "ui_92000000-0000-0000-0000-%012d", idx + 1),
        binding: binding,
        settings: settings,
        direction: "download",
        declaration: idx.isMultiple(of: 2) ? .object([:]) : .object(["name": .string("   ")]),
        file: .object(["name": .string(syntheticName)]),
        failure: nil
      )
      let fileOnlyView = InterruptedTransferPresentation(journal: fileOnlyJournal)
      #expect(fileOnlyView.fileName == "Unnamed file")
      #expect(
        fileOnlyView.accessibilitySummaryLabel
          == "Interrupted download, Unnamed file. \(InterruptedTransferPresentation.absentReasonFallback)"
      )
      #expect(fileOnlyView.reconcileAccessibilityLabel == "Reconcile download for Unnamed file")

      // 3. Mismatched declaration vs file metadata must still fall back if either side carries credentials.
      let safeDeclUnsafeFile = try TransferRecoveryFixtureCLI.makeJournal(
        id: String(format: "ui_93000000-0000-0000-0000-%012d", idx + 1),
        binding: binding,
        settings: settings,
        direction: "download",
        declaration: .object(["name": .string("quarterly-report.pdf")]),
        file: .object(["name": .string(syntheticName)]),
        failure: nil
      )
      let unsafeDeclSafeFile = try TransferRecoveryFixtureCLI.makeJournal(
        id: String(format: "ui_94000000-0000-0000-0000-%012d", idx + 1),
        binding: binding,
        settings: settings,
        direction: "upload",
        declaration: .object(["name": .string(syntheticName)]),
        file: .object(["name": .string("quarterly-report.pdf")]),
        failure: nil
      )
      #expect(
        InterruptedTransferPresentation(journal: safeDeclUnsafeFile).fileName == "Unnamed file")
      #expect(
        InterruptedTransferPresentation(journal: unsafeDeclSafeFile).fileName == "Unnamed file")

      for view in [declarationView, fileOnlyView] {
        for token in forbiddenTokens {
          #expect(
            !view.fileName.contains(token),
            "Leaked \(token) in fileName for \(syntheticName): \(view.fileName)")
          #expect(
            !view.accessibilitySummaryLabel.contains(token),
            "Leaked \(token) in VoiceOver summary for \(syntheticName): \(view.accessibilitySummaryLabel)"
          )
          #expect(
            !view.reconcileAccessibilityLabel.contains(token),
            "Leaked \(token) in Reconcile label for \(syntheticName): \(view.reconcileAccessibilityLabel)"
          )
        }
      }
    }

    // 4. Ordinary filenames remain preserved across declaration and file metadata.
    let ordinaryCases: [(input: String, expected: String)] = [
      ("quarterly-report.pdf", "quarterly-report.pdf"),
      ("/Users/alice/Private/quarterly-report.pdf", "quarterly-report.pdf"),
      ("Basic Plan.pdf", "Basic Plan.pdf"),
      ("/Users/alice/Private/Basic Plan.pdf", "Basic Plan.pdf"),
      ("Basic Plan (2026).pdf", "Basic Plan (2026).pdf"),
      ("Basic Plan 2.pdf", "Basic Plan 2.pdf"),
      ("Basic Plan (1).pdf", "Basic Plan (1).pdf"),
      ("field-notes.txt", "field-notes.txt"),
      ("Project Notes (2026).docx", "Project Notes (2026).docx"),
      ("weekly-digest.pdf", "weekly-digest.pdf"),
      ("Daily Digest (2026).pdf", "Daily Digest (2026).pdf"),
      ("basic-overview.pdf", "basic-overview.pdf"),
      ("icon@2x.png", "icon@2x.png"),
      ("hero@3x.webp", "hero@3x.webp"),
      ("Q4-Transport-Security-Spec.pdf", "Q4-Transport-Security-Spec.pdf"),
      ("us-west-2b-host-ed25519.pub", "us-west-2b-host-ed25519.pub"),
    ]
    for (idx, item) in ordinaryCases.enumerated() {
      let declJournal = try TransferRecoveryFixtureCLI.makeJournal(
        id: String(format: "ui_95000000-0000-0000-0000-%012d", idx + 1),
        binding: binding,
        settings: settings,
        direction: "upload",
        declaration: .object(["name": .string(item.input)]),
        failure: nil
      )
      let fileJournal = try TransferRecoveryFixtureCLI.makeJournal(
        id: String(format: "ui_96000000-0000-0000-0000-%012d", idx + 1),
        binding: binding,
        settings: settings,
        direction: "download",
        declaration: .object([:]),
        file: .object(["name": .string(item.input)]),
        failure: nil
      )
      #expect(InterruptedTransferPresentation(journal: declJournal).fileName == item.expected)
      #expect(InterruptedTransferPresentation(journal: fileJournal).fileName == item.expected)
    }
  }

  @Test
  func
    fileLibraryPreservesOriginalRecordFullSafeSearchAndDistinctDeletePromptsWhileAbbreviatingCompactDisplay()
    async throws
  {
    let fixtureRoot = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: fixtureRoot) }
    let appRoot = fixtureRoot.appendingPathComponent("AppRoot", isDirectory: true)
    let controlURL = fixtureRoot.appendingPathComponent("transfer_fixture.json", isDirectory: false)

    let invoiceName =
      String(repeating: "a", count: 60) + "invoice" + String(repeating: "b", count: 40) + ".pdf"
    let receiptName =
      String(repeating: "a", count: 60) + "receipt" + String(repeating: "b", count: 40) + ".pdf"
    let invoiceID = "file_d0710000000000000000000000000091"
    let receiptID = "file_d0710000000000000000000000000092"
    let basicPlanID = "file_d0710000000000000000000000000093"
    let credFileID = "file_d0710000000000000000000000000094"

    // 1. Compact display abbreviates both 111-character names to the same <=96-char head…tail string,
    //    while full safe sanitization preserves their complete untruncated names and redacts credentials.
    #expect(InterruptedTransferPresentation.sanitizeFullFileNameString(invoiceName) == invoiceName)
    #expect(InterruptedTransferPresentation.sanitizeFullFileNameString(receiptName) == receiptName)
    let compactInvoice = InterruptedTransferPresentation.sanitizeFileNameString(invoiceName)
    let compactReceipt = InterruptedTransferPresentation.sanitizeFileNameString(receiptName)
    #expect(compactInvoice == compactReceipt)
    #expect(compactInvoice.count <= InterruptedTransferPresentation.maxFileNameCharacters)
    #expect(compactInvoice.contains("…"))
    #expect(!compactInvoice.contains("invoice"))
    #expect(!compactReceipt.contains("receipt"))

    let control = TransferFixtureControl(
      mode: "manual",
      failResumeMessage: nil,
      seedJournals: [],
      seedFiles: [
        .init(
          id: receiptID,
          name: receiptName,
          mediaType: "application/pdf",
          contentUTF8: "receipt-disposable-fixture"
        ),
        .init(
          id: invoiceID,
          name: invoiceName,
          mediaType: "application/pdf",
          contentUTF8: "invoice-disposable-fixture"
        ),
        .init(
          id: basicPlanID,
          name: "Basic Plan.pdf",
          mediaType: "application/pdf",
          contentUTF8: "basic-plan-disposable-fixture"
        ),
        .init(
          id: credFileID,
          name: "Basic demo",
          mediaType: "text/plain",
          contentUTF8: "credential-name-disposable-fixture"
        ),
      ]
    )
    try JSONEncoder().encode(control).write(to: controlURL, options: .atomic)

    let cli = TransferRecoveryFixtureCLI(directory: fixtureRoot)
    let settings = ConnectionSettings(
      executable: "/embedded/FoundationRuntime",
      configuration: appRoot.appendingPathComponent("Runtime/config.json").path)
    let store = PrivateStore(root: appRoot.appendingPathComponent("Drafts", isDirectory: true))
    try await TransferRecoveryFixtureCLI.seedStoreIfNeeded(
      store: store, settings: settings, directory: fixtureRoot)

    let session = MobileSession(transferFixture: true, root: appRoot, client: cli)
    await session.activate()
    let filesQuery = ReadQuery(.files)
    await session.model.load(filesQuery)
    let rawItems = session.model.resource(filesQuery).items
    let allLoaded = SharedFileItem.items(from: rawItems)
    #expect(allLoaded.count == 4)

    // 2. Loaded records and filtered items keep exact original records for operations.
    let invoiceSearchMatches = InterruptedTransferPresentation.filteredFileItems(
      from: allLoaded,
      search: "invoice",
      actorID: session.model.actor?.id,
      nameFor: session.model.name(for:)
    )
    #expect(invoiceSearchMatches.map(\.id) == [invoiceID])
    let matchedInvoice = try #require(invoiceSearchMatches.first)
    #expect(matchedInvoice.name == invoiceName)
    #expect(matchedInvoice.raw["name"]?.string == invoiceName)

    let receiptSearchMatches = InterruptedTransferPresentation.filteredFileItems(
      from: allLoaded,
      search: "receipt",
      actorID: session.model.actor?.id,
      nameFor: session.model.name(for:)
    )
    #expect(receiptSearchMatches.map(\.id) == [receiptID])
    let matchedReceipt = try #require(receiptSearchMatches.first)
    #expect(matchedReceipt.name == receiptName)
    #expect(matchedReceipt.raw["name"]?.string == receiptName)

    // Ordinary spaced "Basic Plan.pdf" is findable, whereas credential-bearing "Basic demo" is not exposed via search.
    let basicSearchMatches = InterruptedTransferPresentation.filteredFileItems(
      from: allLoaded,
      search: "Basic",
      actorID: session.model.actor?.id,
      nameFor: session.model.name(for:)
    )
    #expect(basicSearchMatches.map(\.id) == [basicPlanID])
    let demoSearchMatches = InterruptedTransferPresentation.filteredFileItems(
      from: allLoaded,
      search: "demo",
      actorID: session.model.actor?.id,
      nameFor: session.model.name(for:)
    )
    #expect(demoSearchMatches.isEmpty)
    let unnamedSearchMatches = InterruptedTransferPresentation.filteredFileItems(
      from: allLoaded,
      search: "Unnamed file",
      actorID: session.model.actor?.id,
      nameFor: session.model.name(for:)
    )
    #expect(unnamedSearchMatches.map(\.id) == [credFileID])
    #expect(unnamedSearchMatches.first?.raw["name"]?.string == "Basic demo")

    // Name sorting distinguishes the two long filenames by their full middle words ("invoice" < "receipt").
    let sortedByName = InterruptedTransferPresentation.filteredFileItems(
      from: allLoaded,
      sort: .name,
      ascending: true,
      actorID: session.model.actor?.id,
      nameFor: session.model.name(for:)
    )
    #expect(sortedByName.map(\.id) == [invoiceID, receiptID, basicPlanID, credFileID])

    // 3. Delete confirmation prompts retain full safe names (distinguishing invoice vs receipt) while redacting credentials.
    let invoiceDeleteTitle = InterruptedTransferPresentation.deleteConfirmationButtonTitle(
      for: matchedInvoice)
    let receiptDeleteTitle = InterruptedTransferPresentation.deleteConfirmationButtonTitle(
      for: matchedReceipt)
    let invoiceDeleteMessage = InterruptedTransferPresentation.deleteConfirmationMessage(
      for: matchedInvoice)
    let receiptDeleteMessage = InterruptedTransferPresentation.deleteConfirmationMessage(
      for: matchedReceipt)
    #expect(invoiceDeleteTitle != receiptDeleteTitle)
    #expect(invoiceDeleteMessage != receiptDeleteMessage)
    #expect(invoiceDeleteTitle == "Delete \"\(invoiceName)\"")
    #expect(receiptDeleteTitle == "Delete \"\(receiptName)\"")
    #expect(invoiceDeleteMessage.contains("invoice"))
    #expect(!invoiceDeleteMessage.contains("…"))
    #expect(receiptDeleteMessage.contains("receipt"))
    #expect(!receiptDeleteMessage.contains("…"))

    let credItem = try #require(unnamedSearchMatches.first)
    #expect(
      InterruptedTransferPresentation.deleteConfirmationButtonTitle(for: credItem)
        == "Delete \"Unnamed file\"")
    #expect(
      !InterruptedTransferPresentation.deleteConfirmationMessage(for: credItem).contains("Basic"))

    // 4. Downloading and deleting use the exact original records without metadata-mismatch errors
    //    and mutate only the targeted record while leaving sibling long-name files intact.
    let invoiceDownloadedURL = try await session.model.downloadFile(
      try #require(matchedInvoice.attachment))
    #expect(FileManager.default.fileExists(atPath: invoiceDownloadedURL.path))
    let credDownloadedURL = try await session.model.downloadFile(
      try #require(credItem.attachment))
    #expect(FileManager.default.fileExists(atPath: credDownloadedURL.path))

    _ = try await session.model.perform(
      .init(
        .fileDelete,
        target: matchedInvoice.id,
        body: .object(["reason": .string("explicit owner-requested content deletion")]),
        revision: matchedInvoice.revision))
    await session.model.load(filesQuery, reset: true)
    let remainingActive = InterruptedTransferPresentation.filteredFileItems(
      from: session.model.resource(filesQuery).items,
      location: .all,
      actorID: session.model.actor?.id,
      nameFor: session.model.name(for:)
    )
    #expect(remainingActive.map(\.id).contains(receiptID))
    #expect(remainingActive.map(\.id).contains(basicPlanID))
    #expect(!remainingActive.map(\.id).contains(invoiceID))

    await session.close()
  }

  @Test
  func transferRecoveryFixtureLifecycleCoversDisabledWritesRetryFailureAndSuccessfulClearing()
    async throws
  {
    let fixtureRoot = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: fixtureRoot) }
    let appRoot = fixtureRoot.appendingPathComponent("AppRoot", isDirectory: true)
    let controlURL = fixtureRoot.appendingPathComponent("transfer_fixture.json", isDirectory: false)

    let initialControl = TransferFixtureControl(
      mode: "ai",
      failResumeMessage: nil,
      seedJournals: [
        .init(
          id: "ui_11111111-1111-1111-1111-111111111111",
          direction: "upload",
          name: "quarterly-report.pdf",
          mediaType: "application/pdf",
          contentUTF8: "upload-bytes-for-quarterly-report",
          fileID: nil,
          failure: "Interrupted at /Users/alice/Quarterly Plans/notes.txt",
          createRetainedLocalFile: true
        ),
        .init(
          id: "ui_22222222-2222-2222-2222-222222222222",
          direction: "download",
          name: "quarterly-report.pdf",
          mediaType: "application/pdf",
          contentUTF8: "download-bytes-for-quarterly-report",
          fileID: "file_d0710000000000000000000000000002",
          failure: nil,
          createRetainedLocalFile: true
        ),
      ]
    )
    try JSONEncoder().encode(initialControl).write(to: controlURL, options: .atomic)

    let cli = TransferRecoveryFixtureCLI(directory: fixtureRoot)
    let settings = ConnectionSettings(
      executable: "/embedded/FoundationRuntime",
      configuration: appRoot.appendingPathComponent("Runtime/config.json").path)
    let store = PrivateStore(root: appRoot.appendingPathComponent("Drafts", isDirectory: true))
    try await TransferRecoveryFixtureCLI.seedStoreIfNeeded(
      store: store, settings: settings, directory: fixtureRoot)

    let session = MobileSession(transferFixture: true, root: appRoot, client: cli)
    await session.activate()
    try await session.model.refreshTransfers()
    #expect(!session.manualAvailable, "AI mode must disable manual transfer reconciliation writes.")
    let seededJournals = InterruptedTransferPresentation.sorted(
      journals: session.model.transferJournals)
    #expect(seededJournals.count == 2)
    let seededUploadView = InterruptedTransferPresentation(
      journal: try #require(seededJournals.first { $0.direction == "upload" }))
    #expect(seededUploadView.reason == InterruptedTransferPresentation.unsafeReasonFallback)
    for leaked in ["/Users", "alice", "Quarterly", "Plans", "notes.txt", "Plans/notes.txt"] {
      #expect(!seededUploadView.reason.contains(leaked))
      #expect(!seededUploadView.accessibilitySummaryLabel.contains(leaked))
    }

    // Switch to manual mode with a simulated retry failure containing an unquoted spaced path and token.
    var failingControl = initialControl
    failingControl.mode = "manual"
    failingControl.failResumeMessage =
      "Relay write failed for /private/var/mobile/Quarterly Plans/notes.txt with token=ghp_1234567890abcdef1234567890"
    try JSONEncoder().encode(failingControl).write(to: controlURL, options: .atomic)
    await session.model.refreshCurrent()
    await session.model.load(ReadQuery(.status))
    for _ in 0..<40 where !session.manualAvailable {
      try await Task.sleep(for: .milliseconds(20))
    }
    #expect(session.manualAvailable)

    let journalsBeforeRetry = InterruptedTransferPresentation.sorted(
      journals: session.model.transferJournals)
    let uploadJournal = try #require(journalsBeforeRetry.first { $0.direction == "upload" })
    do {
      try await session.model.resumeTransfer(uploadJournal)
      Issue.record("Expected simulated retry failure.")
    } catch {
      let sanitized = InterruptedTransferPresentation.sanitizeErrorText(error.localizedDescription)
      let reloadedUpload = try #require(
        session.model.transferJournals.first { $0.id == uploadJournal.id })
      let retriedView = InterruptedTransferPresentation(
        journal: reloadedUpload, retryFailureOverride: sanitized)
      let persistedReloadView = InterruptedTransferPresentation(journal: reloadedUpload)
      #expect(
        sanitized
          == InterruptedTransferPresentation.SafeReasonCategory.connectionOrRelay.rawValue)
      #expect(retriedView.reason == sanitized)
      #expect(persistedReloadView.reason == sanitized)
      for leaked in [
        "/private/var", "Quarterly", "Plans", "notes.txt", "Plans/notes.txt", "ghp_1234567890",
      ] {
        #expect(!sanitized.contains(leaked))
        #expect(!retriedView.reason.contains(leaked))
        #expect(!retriedView.accessibilitySummaryLabel.contains(leaked))
        #expect(!persistedReloadView.reason.contains(leaked))
        #expect(!persistedReloadView.accessibilitySummaryLabel.contains(leaked))
      }
    }
    #expect(
      InterruptedTransferPresentation.sorted(journals: session.model.transferJournals).count == 2)

    // Also verify an unclassified internal retry failure with an unquoted spaced path hits .fallback.
    var internalFailControl = failingControl
    internalFailControl.failResumeCode = "internal"
    internalFailControl.failResumeMessage =
      "Unexpected failure on /private/var/mobile/Quarterly Plans/notes.txt"
    try JSONEncoder().encode(internalFailControl).write(to: controlURL, options: .atomic)

    let downloadJournal = try #require(
      InterruptedTransferPresentation.sorted(journals: session.model.transferJournals).first {
        $0.direction == "download"
      })
    do {
      try await session.model.resumeTransfer(downloadJournal)
      Issue.record("Expected simulated internal retry failure.")
    } catch {
      let sanitized = InterruptedTransferPresentation.sanitizeErrorText(
        error.localizedDescription)
      let retriedDownloadView = InterruptedTransferPresentation(
        journal: downloadJournal, retryFailureOverride: sanitized)
      #expect(sanitized == InterruptedTransferPresentation.unsafeReasonFallback)
      #expect(retriedDownloadView.reason == InterruptedTransferPresentation.unsafeReasonFallback)
      for leaked in ["/private/var", "Quarterly", "Plans", "notes.txt", "Plans/notes.txt"] {
        #expect(!sanitized.contains(leaked))
        #expect(!retriedDownloadView.reason.contains(leaked))
        #expect(!retriedDownloadView.accessibilitySummaryLabel.contains(leaked))
      }
    }

    // Verify a standalone short-bearer retry failure without paths uses a safe category across banner, row, and persisted reload.
    var shortBearerFailControl = failingControl
    shortBearerFailControl.failResumeCode = "unavailable"
    shortBearerFailControl.failResumeMessage = "Relay rejected Bearer abc123"
    try JSONEncoder().encode(shortBearerFailControl).write(to: controlURL, options: .atomic)

    do {
      try await session.model.resumeTransfer(uploadJournal)
      Issue.record("Expected simulated short-bearer retry failure.")
    } catch {
      let sanitized = InterruptedTransferPresentation.sanitizeErrorText(
        error.localizedDescription)
      let reloadedUpload = try #require(
        session.model.transferJournals.first { $0.id == uploadJournal.id })
      let retriedView = InterruptedTransferPresentation(
        journal: reloadedUpload, retryFailureOverride: sanitized)
      let persistedReloadView = InterruptedTransferPresentation(journal: reloadedUpload)
      let expected = InterruptedTransferPresentation.SafeReasonCategory.connectionOrRelay.rawValue
      #expect(sanitized == expected)
      #expect(retriedView.reason == expected)
      #expect(persistedReloadView.reason == expected)
      for leaked in ["Bearer", "bearer", "abc123"] {
        #expect(!sanitized.contains(leaked))
        #expect(!retriedView.reason.contains(leaked))
        #expect(!retriedView.accessibilitySummaryLabel.contains(leaked))
        #expect(!persistedReloadView.reason.contains(leaked))
        #expect(!persistedReloadView.accessibilitySummaryLabel.contains(leaked))
      }
    }

    // Clear failure and verify both upload and download reconcile and clear from incomplete list.
    var healthyControl = failingControl
    healthyControl.failResumeMessage = nil
    try JSONEncoder().encode(healthyControl).write(to: controlURL, options: .atomic)

    for journal in InterruptedTransferPresentation.sorted(journals: session.model.transferJournals)
    {
      try await session.model.resumeTransfer(journal)
    }
    #expect(
      InterruptedTransferPresentation.sorted(journals: session.model.transferJournals).isEmpty)
    #expect(session.model.transferJournals.count == 2)
    #expect(session.model.transferJournals.allSatisfy { $0.complete })

    await session.close()
  }

  @Test
  func deviceCopyAndDefaultNamesMatchPadAndPhoneIdioms() async throws {
    let padCopy = MobileDeviceCopy(idiom: .pad)
    #expect(padCopy.deviceNoun == "iPad")
    #expect(padCopy.symbolName == "ipad")
    #expect(padCopy.defaultDeviceName == "Founder iPad")
    #expect(padCopy.prepareKeysSectionTitle == "Prepare independent iPad keys")
    #expect(padCopy.thisDeviceSectionTitle == "This iPad")
    #expect(padCopy.messageHistorySubtitle == "History on this iPad")
    #expect(padCopy.emptySavedChatsMessage == "No saved chats on this iPad.")
    #expect(padCopy.deleteLocalChatMessage == "Removes this local conversation from this iPad.")
    #expect(padCopy.configureChatProviderTitle == "Configure an AI provider on this iPad")
    #expect(padCopy.configureChatProviderDetail.contains("this iPad's Keychain"))
    #expect(!padCopy.configureChatProviderDetail.contains("iPhone"))
    #expect(padCopy.keychainStorageFootnote.contains("this iPad's Keychain"))
    #expect(!padCopy.keychainStorageFootnote.contains("iPhone"))
    #expect(padCopy.workerSignInGuideText.contains("from this iPad:"))
    #expect(!padCopy.workerSignInGuideText.contains("iPhone"))
    #expect(padCopy.libraryLocalSectionTitle == "On this iPad")
    #expect(padCopy.privateKnowledgeTitle == "Private to this iPad")

    let phoneCopy = MobileDeviceCopy(idiom: .phone)
    #expect(phoneCopy.deviceNoun == "iPhone")
    #expect(phoneCopy.symbolName == "iphone")
    #expect(phoneCopy.defaultDeviceName == "Founder iPhone")
    #expect(phoneCopy.prepareKeysSectionTitle == "Prepare independent iPhone keys")
    #expect(phoneCopy.thisDeviceSectionTitle == "This iPhone")
    #expect(phoneCopy.messageHistorySubtitle == "History on this iPhone")
    #expect(phoneCopy.emptySavedChatsMessage == "No saved chats on this iPhone.")
    #expect(
      phoneCopy.deleteLocalChatMessage == "Removes this local conversation from this iPhone.")
    #expect(phoneCopy.configureChatProviderTitle == "Configure an AI provider on this iPhone")
    #expect(phoneCopy.configureChatProviderDetail.contains("this iPhone's Keychain"))
    #expect(!phoneCopy.configureChatProviderDetail.contains("iPad"))
    #expect(phoneCopy.keychainStorageFootnote.contains("this iPhone's Keychain"))
    #expect(!phoneCopy.keychainStorageFootnote.contains("iPad"))
    #expect(phoneCopy.workerSignInGuideText.contains("from this iPhone:"))
    #expect(!phoneCopy.workerSignInGuideText.contains("iPad"))
    #expect(phoneCopy.libraryLocalSectionTitle == "On this iPhone")
    #expect(phoneCopy.privateKnowledgeTitle == "Private to this iPhone")

    let padRoot = try fixtureDirectory()
    let phoneRoot = try fixtureDirectory()
    defer {
      try? FileManager.default.removeItem(at: padRoot)
      try? FileManager.default.removeItem(at: phoneRoot)
    }

    let padSession = MobileSession(
      preview: true, root: padRoot, client: PreviewCLI(), deviceIdiom: .pad)
    #expect(padSession.deviceIdiom == .pad)
    #expect(padSession.deviceName == "Founder iPad")
    padSession.navigation.navigateFromChat(section: .knowledge, model: padSession.model)
    #expect(padSession.navigation.tab == .library)
    #expect(
      padSession.navigation[path: .library] == [
        .records(ReadQuery(.knowledge), title: "Private to this iPad")
      ])

    let phoneSession = MobileSession(
      preview: true, root: phoneRoot, client: PreviewCLI(), deviceIdiom: .phone)
    #expect(phoneSession.deviceIdiom == .phone)
    #expect(phoneSession.deviceName == "Founder iPhone")
    phoneSession.navigation.navigateFromChat(section: .knowledge, model: phoneSession.model)
    #expect(phoneSession.navigation.tab == .library)
    #expect(
      phoneSession.navigation[path: .library] == [
        .records(ReadQuery(.knowledge), title: "Private to this iPhone")
      ])

    await padSession.close()
    await phoneSession.close()
  }

  @Test
  func customDeviceNamePersistsBeforePreparationAcrossPadAndPhoneRelaunches() async throws {
    let root = try fixtureDirectory().resolvingSymlinksInPath()
    defer { try? FileManager.default.removeItem(at: root) }

    let initialPad = MobileSession(root: root, deviceIdiom: .pad)
    #expect(initialPad.deviceName == "Founder iPad")
    initialPad.deviceName = "Elena's Studio iPad"
    await initialPad.close()

    let draftPath = root.appendingPathComponent("setup_device_name.json").path
    let attrs = try FileManager.default.attributesOfItem(atPath: draftPath)
    #expect((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)

    let reopenedPad = MobileSession(root: root, deviceIdiom: .pad)
    #expect(reopenedPad.deviceName == "Elena's Studio iPad")
    await reopenedPad.close()

    let reopenedPhone = MobileSession(root: root, deviceIdiom: .phone)
    #expect(reopenedPhone.deviceName == "Elena's Studio iPad")
    reopenedPhone.deviceName = "   "
    await reopenedPhone.close()

    #expect(!FileManager.default.fileExists(atPath: draftPath))
    let resetPad = MobileSession(root: root, deviceIdiom: .pad)
    #expect(resetPad.deviceName == "Founder iPad")
    await resetPad.close()
    let resetPhone = MobileSession(root: root, deviceIdiom: .phone)
    #expect(resetPhone.deviceName == "Founder iPhone")
    await resetPhone.close()
  }

  @Test
  func enrolledAndPreparedIdentitiesPreserveExistingNamesOnPadAndPhoneUpgrade() async throws {
    // 1. Fresh iPad prepares default "Founder iPad" and replays idempotently across relaunch.
    let padRoot = try fixtureDirectory().resolvingSymlinksInPath()
    defer { try? FileManager.default.removeItem(at: padRoot) }
    let padSession = MobileSession(root: padRoot, deviceIdiom: .pad)
    await padSession.activate()
    #expect(padSession.deviceName == "Founder iPad")
    await padSession.prepareIdentity()
    #expect(padSession.setupError == nil)
    let padRequestData = try #require(padSession.publicRequest)
    let padRequest = try JSONDecoder().decode(JSONValue.self, from: padRequestData)
    #expect(padRequest["name"]?.string == "Founder iPad")
    await padSession.close()

    let reopenedPad = MobileSession(root: padRoot, deviceIdiom: .pad)
    await reopenedPad.activate()
    #expect(reopenedPad.deviceName == "Founder iPad")
    await reopenedPad.prepareIdentity()
    #expect(reopenedPad.setupError == nil)
    let replayedPad = try JSONDecoder().decode(
      JSONValue.self, from: try #require(reopenedPad.publicRequest))
    #expect(replayedPad == padRequest)
    await reopenedPad.close()

    // 2. Existing legacy identity prepared as "Founder iPhone" is preserved on iPad without conflict.
    let legacyRoot = try fixtureDirectory().resolvingSymlinksInPath()
    defer { try? FileManager.default.removeItem(at: legacyRoot) }
    let legacyPhone = MobileSession(root: legacyRoot, deviceIdiom: .phone)
    await legacyPhone.activate()
    #expect(legacyPhone.deviceName == "Founder iPhone")
    await legacyPhone.prepareIdentity()
    let legacyRequest = try JSONDecoder().decode(
      JSONValue.self, from: try #require(legacyPhone.publicRequest))
    #expect(legacyRequest["name"]?.string == "Founder iPhone")
    await legacyPhone.close()

    let upgradedPad = MobileSession(root: legacyRoot, deviceIdiom: .pad)
    await upgradedPad.activate()
    #expect(upgradedPad.deviceName == "Founder iPhone")
    await upgradedPad.prepareIdentity()
    #expect(upgradedPad.setupError == nil)
    let replayedLegacy = try JSONDecoder().decode(
      JSONValue.self, from: try #require(upgradedPad.publicRequest))
    #expect(replayedLegacy == legacyRequest)
    await upgradedPad.close()

    // 3. Custom prepared identity restores from private device.json even if public-request.json was removed.
    let customRoot = try fixtureDirectory().resolvingSymlinksInPath()
    defer { try? FileManager.default.removeItem(at: customRoot) }
    let customPad = MobileSession(root: customRoot, deviceIdiom: .pad)
    await customPad.activate()
    customPad.deviceName = "Ops Field Tablet"
    await customPad.prepareIdentity()
    let customRequest = try JSONDecoder().decode(
      JSONValue.self, from: try #require(customPad.publicRequest))
    #expect(customRequest["name"]?.string == "Ops Field Tablet")
    await customPad.close()

    let exportedRequestURL =
      customRoot
      .appendingPathComponent("Runtime/exchange/public-request.json")
    try FileManager.default.removeItem(at: exportedRequestURL)

    let restoredCustom = MobileSession(root: customRoot, deviceIdiom: .pad)
    await restoredCustom.activate()
    #expect(restoredCustom.deviceName == "Ops Field Tablet")
    await restoredCustom.prepareIdentity()
    #expect(restoredCustom.setupError == nil)
    let regeneratedCustom = try JSONDecoder().decode(
      JSONValue.self, from: try #require(restoredCustom.publicRequest))
    #expect(regeneratedCustom == customRequest)
    await restoredCustom.close()

    // 4. Enrolled identity in connection.json preserves its enrolled device_name across both idioms.
    let enrolledRoot = try fixtureDirectory().resolvingSymlinksInPath()
    defer { try? FileManager.default.removeItem(at: enrolledRoot) }
    let identityDir = enrolledRoot.appendingPathComponent("Runtime/identity", isDirectory: true)
    try FileManager.default.createDirectory(
      at: identityDir, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    let connectionURL = identityDir.appendingPathComponent("connection.json")
    let enrolledProfile = try JSONValue.object([
      "identity": .object([
        "agent_id": .string(PreviewIDs.mira),
        "device_id": .string("device_11111111111111111111111111111111"),
        "device_name": .string("Enrolled Founder iPad Pro"),
        "instance_id": .string("foundation_test"),
        "generation": .integer(1),
      ])
    ]).encoded()
    FileManager.default.createFile(
      atPath: connectionURL.path, contents: enrolledProfile,
      attributes: [.posixPermissions: 0o600])

    let enrolledPad = MobileSession(root: enrolledRoot, deviceIdiom: .pad)
    #expect(enrolledPad.deviceName == "Enrolled Founder iPad Pro")
    enrolledPad.deviceName = "Transient Unsaved Edit"
    #expect(
      !FileManager.default.fileExists(
        atPath: enrolledRoot.appendingPathComponent("setup_device_name.json").path))
    await enrolledPad.close()

    let enrolledPhone = MobileSession(root: enrolledRoot, deviceIdiom: .phone)
    #expect(enrolledPhone.deviceName == "Enrolled Founder iPad Pro")
    await enrolledPhone.close()
  }

  private func makeFixtureNote(
    scope: String, targetID: String, revision: Int64, content: String
  ) -> JSONValue {
    .object([
      "id": .string(scope == "company" ? "note_company" : "note_\(targetID)"),
      "scope": .string(scope),
      "target_id": .string(targetID),
      "revision": .integer(revision),
      "content": .string(content),
      "updated_by": .string(PreviewIDs.mira),
      "updated_at": .integer(1_797_690_000 + revision),
    ])
  }

  private func writeFixtureNotes(_ notes: [String: JSONValue], in directory: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(notes)
    try data.write(to: directory.appendingPathComponent("notes.json"), options: .atomic)
  }

  private func fixtureDirectory() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(
      "FoundationAdaptiveTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(
      at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    return root
  }
}

@MainActor
private final class AutosaveGate {
  private var entered = false
  private var released = false
  private var enteredWaiter: CheckedContinuation<Void, Never>?
  private var releaseWaiter: CheckedContinuation<Void, Never>?

  func waitAtGate() async {
    entered = true
    enteredWaiter?.resume()
    enteredWaiter = nil
    if !released {
      await withCheckedContinuation { releaseWaiter = $0 }
    }
  }

  func waitUntilEntered() async {
    if entered { return }
    await withCheckedContinuation { enteredWaiter = $0 }
  }

  func release() {
    released = true
    releaseWaiter?.resume()
    releaseWaiter = nil
  }
}

private actor GatedNoteRefreshCLI: AgentCLI {
  private let base: PreviewFixtureNoteCLI
  private var gateNextNoteQuery = false
  private var queryStarted = false
  private var startWaiter: CheckedContinuation<Void, Never>?
  private var releaseWaiter: CheckedContinuation<Void, Never>?

  init(directory: URL) {
    self.base = PreviewFixtureNoteCLI(directory: directory)
  }

  func armNextNoteQueryGate() {
    gateNextNoteQuery = true
    queryStarted = false
  }

  func waitUntilNoteQueryStarted() async {
    if queryStarted { return }
    await withCheckedContinuation { startWaiter = $0 }
  }

  func releaseNoteQuery() {
    releaseWaiter?.resume()
    releaseWaiter = nil
  }

  func query(_ query: ReadQuery) async throws -> CLIResponse {
    if query.kind == .note && gateNextNoteQuery {
      gateNextNoteQuery = false
      queryStarted = true
      startWaiter?.resume()
      startWaiter = nil
      await withCheckedContinuation { releaseWaiter = $0 }
    }
    return try await base.query(query)
  }

  func mutate(_ mutation: Mutation, operationID: String) async throws -> CLIResponse {
    try await base.mutate(mutation, operationID: operationID)
  }

  func observations() async -> AsyncThrowingStream<ObservationEvent, any Error> {
    await base.observations()
  }

  func watch(since: String?) async -> AsyncThrowingStream<JSONValue, any Error> {
    await base.watch(since: since)
  }

  func setSubscriptions(_ queries: [ReadQuery]) async throws {
    try await base.setSubscriptions(queries)
  }

  func close() async {
    await base.close()
  }
}

private actor RecordingMutationCLI: AgentCLI {
  private let preview = PreviewCLI()
  private var mutations: [Mutation] = []

  func dispatchedMutations() -> [Mutation] {
    mutations
  }

  func query(_ query: ReadQuery) async throws -> CLIResponse {
    try await preview.query(query)
  }

  func mutate(_ mutation: Mutation, operationID: String) async throws -> CLIResponse {
    mutations.append(mutation)
    return try await preview.mutate(mutation, operationID: operationID)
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
    await preview.close()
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

private actor SlowChatModelClient: ChatModelClient {
  private var started = false
  private var gateOpened = false
  private var startWaiter: CheckedContinuation<Void, Never>?
  private var gateWaiter: CheckedContinuation<Void, Never>?

  func discoverProviders(cli: any AgentCLI, settings: ConnectionSettings) async
    -> [ChatProviderOption]
  {
    [
      ChatProviderOption(
        id: "gemini", version: "https", path: "https://generativelanguage.googleapis.com/v1beta",
        authentication: "authenticated", models: ["gemini-2.5-pro"])
    ]
  }

  func complete(
    prompt: String, provider: ChatProviderOption, model: String, timeout: Int
  ) async throws -> String {
    if !started {
      started = true
      startWaiter?.resume()
      startWaiter = nil
    }
    if !gateOpened {
      await withCheckedContinuation { gateWaiter = $0 }
    }
    try Task.checkCancellation()
    if !prompt.contains("EXECUTED_STEP_OBSERVATIONS_JSON") {
      return #"{"reply":"Reading inbox...","actions":[{"type":"read","query_kind":"inbox"}]}"#
    }
    return #"{"reply":"Completed background chat turn without cancellation.","actions":[]}"#
  }

  func waitUntilStarted() async {
    if started { return }
    await withCheckedContinuation { startWaiter = $0 }
  }

  func releaseCompletion() {
    gateOpened = true
    gateWaiter?.resume()
    gateWaiter = nil
  }
}

private final class InterceptingURLProtocol: URLProtocol, @unchecked Sendable {
  static let shared = InterceptingURLProtocol()
  private let lock = NSLock()
  private var _lastBodySize = 0
  private var _lastBodyText = ""
  private var _lastFullBodyText = ""

  var lastBodySize: Int { lock.withLock { _lastBodySize } }
  var lastBodyText: String { lock.withLock { _lastBodyText } }
  var lastFullBodyText: String { lock.withLock { _lastFullBodyText } }

  func reset() {
    lock.withLock {
      _lastBodySize = 0
      _lastBodyText = ""
      _lastFullBodyText = ""
    }
  }

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    var bodyData = request.httpBody ?? Data()
    if bodyData.isEmpty, let stream = request.httpBodyStream {
      stream.open()
      var buffer = [UInt8](repeating: 0, count: 65_536)
      while stream.hasBytesAvailable {
        let read = stream.read(&buffer, maxLength: buffer.count)
        if read <= 0 { break }
        bodyData.append(buffer, count: read)
      }
      stream.close()
    }
    Self.shared.lock.withLock {
      Self.shared._lastBodySize = bodyData.count
      Self.shared._lastBodyText = String(decoding: bodyData.suffix(2048), as: UTF8.self)
      Self.shared._lastFullBodyText = String(decoding: bodyData.prefix(8192), as: UTF8.self)
    }
    let responseJSON: String
    if request.url?.absoluteString.contains("anthropic") == true {
      responseJSON =
        #"{"content":[{"type":"text","text":"{\"reply\":\"Anthropic cached prompt ok\",\"actions\":[]}"}]}"#
    } else {
      responseJSON =
        #"{"candidates":[{"content":{"parts":[{"text":"{\"reply\":\"Gemini large prompt ok\",\"actions\":[]}"}]}}]}"#
    }
    let response = HTTPURLResponse(
      url: request.url ?? URL(string: "https://example.com")!,
      statusCode: 200, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"])!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data(responseJSON.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}
