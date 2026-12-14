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
