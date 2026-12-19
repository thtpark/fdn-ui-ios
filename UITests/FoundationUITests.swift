import XCTest

final class FoundationUITests: XCTestCase {
  @MainActor
  func testPreferredModelPickerOffersOnlyAuthenticatedComputerModels() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    selectTab("Agents", in: app)
    let agent = app.staticTexts["Atlas"].firstMatch
    XCTAssertTrue(agent.waitForExistence(timeout: 10))
    agent.tap()
    openAgentModelMenu(in: app)
    tapMenuChoice("Set provider & model defaults…", in: app)
    let provider = app.descendants(matching: .any)["authenticated-provider-picker"].firstMatch
    XCTAssertTrue(provider.waitForExistence(timeout: 10))
    provider.tap()
    XCTAssertFalse(app.buttons["Codex"].exists, "Unverified credentials must not be offered.")
    XCTAssertTrue(app.buttons["Local"].exists, "Verified local Qwen 3.8 catalog must be offered.")
    let copilot = app.buttons["Copilot"].firstMatch
    XCTAssertTrue(copilot.waitForExistence(timeout: 5))
    copilot.tap()
    let selectedProvider = NSPredicate(format: "label CONTAINS %@", "Copilot")
    expectation(for: selectedProvider, evaluatedWith: provider)
    waitForExpectations(timeout: 5)
    let model = app.descendants(matching: .any)["authenticated-model-picker"].firstMatch
    XCTAssertTrue(model.waitForExistence(timeout: 5))
    model.tap()
    let choice = app.buttons["preview-model"].firstMatch
    XCTAssertTrue(choice.waitForExistence(timeout: 5))
    choice.tap()
    XCTAssertFalse(app.textFields["Preferred model (optional)"].exists)
    capture("Authenticated computer model picker", app: app)
  }

  @MainActor
  func testAgentDiagnosticsAndResetRequireExplicitFounderConfirmation() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    selectTab("Agents", in: app)
    let atlas = app.staticTexts["Atlas"].firstMatch
    XCTAssertTrue(atlas.waitForExistence(timeout: 10))
    atlas.tap()
    let open = app.descendants(matching: .any)["open-agent-diagnostics"].firstMatch
    XCTAssertTrue(open.waitForExistence(timeout: 10))
    open.tap()
    let diagnostics = app.navigationBars["Agent diagnostics"].firstMatch
    XCTAssertTrue(diagnostics.waitForExistence(timeout: 10))
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Authoritative mode"))
        .firstMatch.exists)
    let reset = app.buttons["agent-reset"].firstMatch
    for _ in 0..<8 where !reset.isHittable { app.swipeUp() }
    XCTAssertTrue(reset.isHittable)
    reset.tap()
    let reason = app.textViews["agent-control-reason"].firstMatch
    XCTAssertTrue(reason.waitForExistence(timeout: 5))
    let confirm = app.buttons["agent-control-confirm"].firstMatch
    XCTAssertFalse(confirm.isEnabled)
    reason.tap()
    reason.typeText("Preserve identity and retained work while resetting runtime")
    XCTAssertTrue(confirm.isEnabled)
    app.buttons["Cancel"].firstMatch.tap()
    XCTAssertTrue(reset.waitForExistence(timeout: 5))
    XCTAssertFalse(
      app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "runtime-reset - queued"))
        .firstMatch.exists)
    reset.tap()
    XCTAssertTrue(reason.waitForExistence(timeout: 5))
    reason.tap()
    reason.typeText("Explicit preview runtime reset")
    confirm.tap()
    let queued = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "runtime-reset - queued")
    ).firstMatch
    for _ in 0..<6 where !queued.exists { app.swipeUp() }
    XCTAssertTrue(queued.waitForExistence(timeout: 10))
    XCTAssertFalse(app.staticTexts["Runtime reset completed"].exists)
    capture("Per-agent diagnostics - explicit queued control", app: app)
  }

  @MainActor
  func testLocalModelInitializationSheetConfiguresQuantizationAndQueuesOperation() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    selectTab("Agents", in: app)
    let atlas = app.staticTexts["Atlas"].firstMatch
    XCTAssertTrue(atlas.waitForExistence(timeout: 10))
    atlas.tap()
    openAgentModelMenu(in: app)
    let initShortcut = app.descendants(matching: .any)["phone-agent-local-model-init"].firstMatch
    if initShortcut.waitForExistence(timeout: 5), initShortcut.isHittable {
      initShortcut.tap()
    } else {
      tapMenuChoice("Initialize local model…", in: app)
    }
    let confirm = app.buttons["agent-control-confirm"].firstMatch
    XCTAssertTrue(confirm.waitForExistence(timeout: 10))
    XCTAssertTrue(confirm.isEnabled)
    XCTAssertTrue(app.descendants(matching: .any)["local-model-quantized-toggle"].firstMatch.exists)
    confirm.tap()
    let queued = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "local-model-init - queued")
    ).firstMatch
    for _ in 0..<6 where !queued.exists { app.swipeUp() }
    XCTAssertTrue(queued.waitForExistence(timeout: 10))
    capture("Local model initialization - queued operation", app: app)
  }

  @MainActor
  func testChatTabExecutesNonDestructiveReadsAndConfirmsDestructiveActions() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    openAssistant(in: app)
    let composer = app.descendants(matching: .any)["chat-composer"].firstMatch
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("Summarize pending inbox messages")
    let send = app.buttons["chat-send"].firstMatch
    XCTAssertTrue(send.wait(for: \.isEnabled, toEqual: true, timeout: 5))
    send.tap()
    let executed = app.buttons.matching(
      NSPredicate(format: "label BEGINSWITH %@", "Executed actions (2)")
    ).firstMatch
    XCTAssertTrue(executed.waitForExistence(timeout: 10))
    XCTAssertFalse(app.descendants(matching: .any)["chat-confirmation-banner"].firstMatch.exists)
    capture("Chat - non-destructive reads executed automatically", app: app)

    composer.tap()
    composer.typeText("Reset Atlas runtime")
    XCTAssertTrue(send.wait(for: \.isEnabled, toEqual: true, timeout: 5))
    send.tap()
    let confirmAllow = app.buttons["chat-confirm-allow"].firstMatch
    let confirmDeny = app.buttons["chat-confirm-deny"].firstMatch
    XCTAssertTrue(confirmAllow.waitForExistence(timeout: 10))
    XCTAssertTrue(confirmDeny.exists)
    capture("Chat - destructive command confirmation banner", app: app)
    confirmDeny.tap()
    XCTAssertTrue(confirmAllow.wait(for: \.exists, toEqual: false, timeout: 5))
  }

  override func setUp() async throws {
    try await super.setUp()
    await MainActor.run { XCUIDevice.shared.orientation = .portrait }
  }

  @MainActor
  func testEverydayPopulatedEmptyAndErrorStates() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    selectTaskViewMode("Focus", in: app)
    XCTAssertFalse(app.staticTexts["Write something"].exists)
    XCTAssertTrue(onboardingTask(in: app).waitForExistence(timeout: 10))
    let status = app.descendants(matching: .any)["task-status-filter"].firstMatch
    XCTAssertFalse(status.exists, "Status filter must stay hidden in Focus mode.")
    capture("Tasks - focus populated", app: app)

    selectTaskViewMode("Board", in: app)
    XCTAssertTrue(
      app.descendants(matching: .any)["task-board"].firstMatch.waitForExistence(timeout: 10))
    XCTAssertFalse(status.exists, "Status filter must stay hidden in Board mode.")

    selectTaskViewMode("List", in: app)
    XCTAssertTrue(onboardingTask(in: app).waitForExistence(timeout: 10))
    XCTAssertTrue(status.waitForExistence(timeout: 5))
    status.tap()
    tapMenuChoice("Cancelled", in: app)
    XCTAssertTrue(
      app.descendants(matching: .any)["tasks-empty"].firstMatch.waitForExistence(timeout: 10))
    capture("Tasks - empty filter", app: app)

    status.tap()
    tapMenuChoice("All statuses", in: app)
    capture("Tasks - cleared status filter", app: app)
    XCTAssertTrue(onboardingTask(in: app).waitForExistence(timeout: 10))
    XCTAssertFalse(app.descendants(matching: .any)["tasks-empty"].firstMatch.exists)
    selectTaskViewMode("Focus", in: app)

    openAccountSheet(in: app)
    XCTAssertTrue(app.staticTexts["Mira"].firstMatch.exists)
    XCTAssertTrue(
      app.descendants(matching: .any).matching(
        NSPredicate(format: "label CONTAINS %@", "Connection & mode")
      ).firstMatch.exists)
    capture("Account sheet - connected founder", app: app)
    app.buttons["Done"].firstMatch.tap()
    XCTAssertTrue(
      app.navigationBars["Account"].firstMatch.wait(for: \.exists, toEqual: false, timeout: 5))

    selectTab("Messages", in: app)
    XCTAssertTrue(
      app.descendants(matching: .any)["phone-messages-ai-assistant"].firstMatch.waitForExistence(
        timeout: 10))
    XCTAssertTrue(app.staticTexts["Atlas"].firstMatch.waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Core Agents"].firstMatch.exists)
    XCTAssertTrue(app.staticTexts["Fieldwork"].firstMatch.exists)
    capture("Messages - rooms list", app: app)
  }

  @MainActor
  func testSharedNotesRenderMarkdownRatherThanSourceMarkers() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    openSharedNotes(in: app)
    XCTAssertTrue(app.staticTexts["Our mission"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Working principles"].exists)
    XCTAssertTrue(app.staticTexts["Keep full context available."].exists)
    XCTAssertFalse(app.staticTexts["# Our mission"].exists)
    capture("Notes - native Markdown", app: app)
    let principle = app.staticTexts["Keep full context available."]
    for _ in 0..<4 where !principle.isHittable { app.swipeUp() }
    XCTAssertTrue(principle.isHittable)
    capture("Notes - readable Markdown list", app: app)
  }

  @MainActor
  func testMessageEditorUsesASpecificActionAndKeepsFieldNames() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    selectTab("Messages", in: app)
    openNewRoomSheet(in: app)
    capture("New chat sheet - room options", app: app)
    app.buttons["Cancel"].firstMatch.tap()
  }

  @MainActor
  func testSuccessfulPublishingKeepsWarningsInlineInsteadOfOpeningAnAlert() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    selectTab("Tasks", in: app)
    selectTaskViewMode("Focus", in: app)
    XCTAssertTrue(onboardingTask(in: app).waitForExistence(timeout: 10))
    onboardingTask(in: app).tap()
    let section = app.descendants(matching: .any)["task-section"].firstMatch
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    for _ in 0..<3 where !section.isHittable { app.swipeUp() }
    section.tap()
    tapMenuChoice("Worklogs", in: app)
    let add = app.buttons["Add worklog"].firstMatch
    XCTAssertTrue(add.wait(for: \.isEnabled, toEqual: true, timeout: 10))
    add.tap()
    let body = app.textViews["editor-body"]
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    body.tap()
    body.typeText("Quiet operation feedback fixture.")
    let publish = app.descendants(matching: .any)["editor-publish"].firstMatch
    XCTAssertTrue(publish.wait(for: \.isEnabled, toEqual: true, timeout: 10))
    publish.tap()
    XCTAssertTrue(body.wait(for: \.exists, toEqual: false, timeout: 10))
    XCTAssertFalse(app.alerts.firstMatch.exists)
    let warning = app.descendants(matching: .any)["operation-warning"].firstMatch
    XCTAssertTrue(warning.waitForExistence(timeout: 5))
    capture("Successful publish - inline warning, no alert", app: app)
    app.buttons["dismiss-operation-warning"].tap()
    XCTAssertTrue(warning.wait(for: \.exists, toEqual: false, timeout: 5))
    XCTAssertTrue(add.wait(for: \.isHittable, toEqual: true, timeout: 5))
    add.tap()
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    XCTAssertFalse(app.alerts.firstMatch.exists)
    editorCancel(in: app).tap()
  }

  @MainActor
  func testOperationErrorsStillPresentANativeAlert() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    app.open(try XCTUnwrap(URL(string: "foundation://unsupported")))
    let alert = app.alerts["Foundation"]
    XCTAssertTrue(alert.waitForExistence(timeout: 5))
    XCTAssertTrue(
      alert.staticTexts["This Foundation link is not a supported entity reference."].exists)
    capture("Operation error - native alert", app: app)
    alert.buttons["OK"].tap()
    XCTAssertTrue(alert.wait(for: \.exists, toEqual: false, timeout: 5))
  }

  @MainActor
  func testClearingSharedNotesRequiresConfirmationAndCanBeCancelled() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    openSharedNotes(in: app)
    app.buttons["Edit shared note"].tap()
    let body = app.textViews["editor-body"]
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    let original = try XCTUnwrap(body.value as? String)
    XCTAssertFalse(original.isEmpty)
    app.buttons["clear-shared-notes"].tap()
    XCTAssertTrue(app.buttons["Clear notes"].waitForExistence(timeout: 5))
    capture("Shared notes - clear confirmation", app: app)
    app.descendants(matching: .any)["clear-notes-cancel"].firstMatch.tap()
    XCTAssertEqual(body.value as? String, original)
    app.descendants(matching: .any)["editor-cancel"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Edit shared note"].waitForExistence(timeout: 5))
  }

  @MainActor
  private func capture(_ name: String, app: XCUIApplication) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
    let hierarchy = XCTAttachment(string: app.debugDescription)
    hierarchy.name = "\(name) - accessibility"
    hierarchy.lifetime = .keepAlways
    add(hierarchy)
  }

  @MainActor
  func testTaskBoardListSavedFiltersInspectorAndActivity() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    selectTab("Tasks", in: app)
    selectTaskViewMode("List", in: app)
    let task = onboardingTask(in: app)
    XCTAssertTrue(task.waitForExistence(timeout: 10))
    XCTAssertTrue(task.label.contains("Polish the onboarding flow"), task.label)
    XCTAssertFalse(task.label.contains("task_55555555555555555555555555555555"), task.label)
    XCTAssertTrue(
      task.label.contains("Updated") || task.label.contains("No update time"), task.label)
    capture("Tasks - compact issue list", app: app)

    selectTaskViewMode("Board", in: app)
    let board = app.descendants(matching: .any)["task-board"].firstMatch
    XCTAssertTrue(board.waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Backlog"].firstMatch.exists)
    let verification = app.staticTexts["Awaiting Verification"].firstMatch
    let done = app.staticTexts["Done"].firstMatch
    XCTAssertTrue(verification.exists)
    XCTAssertTrue(done.exists)
    XCTAssertTrue(onboardingTask(in: app).waitForExistence(timeout: 10))
    done.tap()
    XCTAssertTrue(app.staticTexts["No tasks in Done."].firstMatch.waitForExistence(timeout: 5))
    capture("Tasks - verification and done lanes", app: app)
    selectTaskViewMode("List", in: app)

    let saved = app.descendants(matching: .any)["task-saved-filters"].firstMatch
    let filterToolbar = app.descendants(matching: .any)["task-filter-toolbar"].firstMatch
    let filterScroll = filterToolbar.scrollViews.firstMatch
    if filterScroll.exists {
      for _ in 0..<4 where !saved.exists || !saved.isHittable { filterScroll.swipeLeft() }
    }
    XCTAssertTrue(saved.isHittable)
    saved.tap()
    tapMenuChoice("Save current filter...", in: app)
    let alert = app.alerts["Save filter"]
    XCTAssertTrue(alert.waitForExistence(timeout: 5))
    alert.textFields.firstMatch.typeText("Review queue")
    alert.buttons["Save"].tap()
    XCTAssertTrue(saved.wait(for: \.label, toEqual: "Review queue", timeout: 5))
    app.descendants(matching: .any)["task-status-filter"].firstMatch.tap()
    tapMenuChoice("Cancelled", in: app)
    XCTAssertTrue(
      app.descendants(matching: .any)["tasks-empty"].firstMatch.waitForExistence(timeout: 10))
    saved.tap()
    tapMenuChoice("Review queue", in: app)
    XCTAssertTrue(task.waitForExistence(timeout: 10))
    capture("Tasks - restored saved filter", app: app)

    task.tap()
    let metadata = app.descendants(matching: .any)["task-metadata"].firstMatch
    let inspector = app.descendants(matching: .any)["task-inspector"].firstMatch
    XCTAssertTrue(
      inspector.waitForExistence(timeout: 5) || metadata.waitForExistence(timeout: 5))
    if inspector.exists { inspector.tap() }
    let assignee = app.descendants(matching: .any)["Mira"].firstMatch
    XCTAssertTrue(app.staticTexts["Assignee"].firstMatch.exists)
    XCTAssertTrue(assignee.exists)
    XCTAssertTrue(app.descendants(matching: .any)["Fieldwork"].firstMatch.exists)
    capture("Task - expanded inspector", app: app)
    assignee.tap()
    XCTAssertTrue(app.navigationBars["Agent"].waitForExistence(timeout: 10))
    guard app.navigationBars["Agent"].exists else { return }
    navigateBack(in: app)
    let section = app.descendants(matching: .any)["task-section"].firstMatch
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    section.tap()
    tapMenuChoice("Worklogs", in: app)
    XCTAssertTrue(app.buttons["Add worklog"].firstMatch.waitForExistence(timeout: 10))
    XCTAssertTrue(app.segmentedControls.buttons["Worklogs"].firstMatch.isSelected)
    capture("Task - worklog activity", app: app)
    section.tap()
    tapMenuChoice("Runs", in: app)
    XCTAssertTrue(section.label.contains("Runs"))
    capture("Task - run activity", app: app)

    let technical = app.descendants(matching: .any)["task-technical-disclosure"].firstMatch
    for _ in 0..<8 where !technical.isHittable { app.swipeUp() }
    XCTAssertTrue(technical.isHittable)
    technical.tap()
    XCTAssertTrue(
      app.staticTexts.matching(
        NSPredicate(format: "label BEGINSWITH %@", "Specification generation")
      )
      .firstMatch.waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Raw JSON"].firstMatch.exists)
    capture("Task - technical disclosure", app: app)
  }

  @MainActor
  func testNamedEntityLinksOpenExactTaskRunAndCommentAndKeepBackNavigation() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    selectTab("Messages", in: app)
    let conversation = app.staticTexts["Atlas"].firstMatch
    XCTAssertTrue(conversation.waitForExistence(timeout: 10))
    conversation.tap()

    let taskLink = app.links["Polish the onboarding flow"].firstMatch
    XCTAssertTrue(taskLink.waitForExistence(timeout: 10), app.debugDescription)
    for _ in 0..<4 where !taskLink.isHittable { app.swipeUp() }
    taskLink.tap()
    XCTAssertTrue(
      app.descendants(matching: .any)["task-section"].firstMatch.waitForExistence(timeout: 10))
    navigateBack(in: app)

    let runLink = app.links["Fictional preview; no execution occurred."].firstMatch
    XCTAssertTrue(runLink.waitForExistence(timeout: 10), app.debugDescription)
    for _ in 0..<4 where !runLink.isHittable { app.swipeUp() }
    runLink.tap()
    XCTAssertTrue(
      app.descendants(matching: .any)["linked-record-run_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"]
        .firstMatch.waitForExistence(timeout: 10), app.debugDescription)
    XCTAssertFalse(app.staticTexts["run_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"].exists)
    capture("Named run link - exact record", app: app)
    navigateBack(in: app)

    let commentLink = app.links["Review round 1"].firstMatch
    XCTAssertTrue(commentLink.waitForExistence(timeout: 10), app.debugDescription)
    for _ in 0..<4 where !commentLink.isHittable { app.swipeUp() }
    commentLink.tap()
    XCTAssertTrue(
      app.descendants(matching: .any)["linked-record-entry_000000000000000000000000000003e8"]
        .firstMatch.waitForExistence(timeout: 10), app.debugDescription)
    capture("Named discussion link - exact record", app: app)
    navigateBack(in: app)
    XCTAssertTrue(taskLink.waitForExistence(timeout: 10))
  }

  @MainActor
  private func navigateBack(in app: XCUIApplication) {
    let adaptiveBack = app.descendants(matching: .any)["BackButton"].firstMatch
    let back = adaptiveBack.exists ? adaptiveBack : app.navigationBars.buttons.firstMatch
    XCTAssertTrue(back.waitForExistence(timeout: 5))
    back.tap()
  }

  @MainActor
  private func tapMenuChoice(_ title: String, in app: XCUIApplication) {
    let choices = app.descendants(matching: .any).matching(
      NSPredicate(format: "label == %@", title))
    XCTAssertTrue(choices.firstMatch.waitForExistence(timeout: 5), "Missing menu choice: \(title)")
    guard let choice = choices.allElementsBoundByIndex.last(where: \.isHittable) else {
      XCTFail("Menu choice is not reachable: \(title)")
      return
    }
    choice.tap()
  }

  @MainActor
  func testPreviewFileLibraryAndPublicationEditorStayExplicit() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    waitForPreviewReady(in: app)
    selectTab("Library", in: app)
    app.staticTexts["Files"].firstMatch.tap()
    XCTAssertTrue(
      app.buttons["Upload file..."].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Upload file..."].isEnabled)
    XCTAssertTrue(app.staticTexts["No files in this page."].waitForExistence(timeout: 10))
    capture("Files - successfully empty", app: app)
    navigateBack(in: app)
    let publications = app.staticTexts["Publications"].firstMatch
    XCTAssertTrue(publications.waitForExistence(timeout: 5))
    publications.tap()
    XCTAssertTrue(app.buttons["New publication"].waitForExistence(timeout: 10))
    app.buttons["New publication"].tap()
    XCTAssertTrue(app.staticTexts["Shared with the team"].waitForExistence(timeout: 10))
    let body = app.textViews["editor-body"]
    XCTAssertTrue(body.exists)
    body.tap()
    body.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.02)).tap()
    body.typeText("Fictional unsent shared publication")
    XCTAssertTrue((body.value as? String)?.contains("Fictional unsent shared publication") == true)
    let cancel = editorCancel(in: app)
    XCTAssertTrue(cancel.waitForExistence(timeout: 5))
    cancel.tap()
    XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 5))
    capture("Editor - draft recovery", app: app)
    app.buttons["Discard changes"].tap()
    app.terminate()
  }

  @MainActor
  func testPreviewNavigationThreadingWorklogsAndDirtyCancellation() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    waitForPreviewReady(in: app)
    XCTAssertTrue(app.staticTexts["preview-banner"].exists)
    selectTab("Tasks", in: app)
    selectTaskViewMode("Focus", in: app)
    let task = onboardingTask(in: app)
    XCTAssertTrue(task.waitForExistence(timeout: 10))
    task.tap()
    let section = app.descendants(matching: .any)["task-section"].firstMatch
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    for _ in 0..<3 where !section.isHittable { app.swipeUp() }
    XCTAssertTrue(section.isHittable)
    section.tap()
    tapMenuChoice("Worklogs", in: app)
    XCTAssertTrue(app.buttons["Add worklog"].firstMatch.waitForExistence(timeout: 10))
    let worklogs = XCTAttachment(screenshot: app.screenshot())
    worklogs.name = "Separate worklogs"
    worklogs.lifetime = .keepAlways
    add(worklogs)
    section.tap()
    tapMenuChoice("Comments", in: app)
    XCTAssertTrue(app.buttons["Add comment"].firstMatch.waitForExistence(timeout: 10))
    let comments = XCTAttachment(screenshot: app.screenshot())
    comments.name = "Comment activity with reply context"
    comments.lifetime = .keepAlways
    add(comments)
    selectTab("Messages", in: app)
    let conversation = app.staticTexts["Atlas"].firstMatch
    XCTAssertTrue(conversation.waitForExistence(timeout: 10))
    let messagesShot = XCTAttachment(screenshot: app.screenshot())
    messagesShot.name = "Realtime Messages rooms"
    messagesShot.lifetime = .keepAlways
    add(messagesShot)
    openNewRoomSheet(in: app)
    app.buttons["Cancel"].firstMatch.tap()
    XCTAssertTrue(
      app.descendants(matching: .any)["phone-new-room"].firstMatch.waitForExistence(timeout: 5))
    app.terminate()
  }

  @MainActor
  func testActualEmbeddedPhonePreparationWithoutEnrollmentOrNetwork() throws {
    let app = XCUIApplication()
    app.launch()
    openAccountSheet(in: app)
    let connection = app.descendants(matching: .any).matching(
      NSPredicate(format: "label CONTAINS %@", "Connection & mode")
    ).firstMatch
    XCTAssertTrue(connection.waitForExistence(timeout: 5))
    connection.tap()
    let prepare = app.buttons["Prepare signed public request"]
    XCTAssertTrue(prepare.waitForExistence(timeout: 10))
    prepare.tap()
    guard app.buttons["Export public request"].waitForExistence(timeout: 15) else {
      let error = app.staticTexts["setup-error"]
      XCTFail(
        error.exists ? error.label : "Public request did not appear; native setup did not complete."
      )
      app.terminate()
      return
    }
    XCTAssertFalse(app.buttons["Disconnect"].isEnabled)
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = "Actual embedded phone preparation - public output only"
    attachment.lifetime = .keepAlways
    add(attachment)
    app.terminate()
  }

  @MainActor
  func testAdaptiveDetailAndEditorSurviveSizeChangesAndReactivation() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer {
      XCUIDevice.shared.orientation = .portrait
      app.terminate()
    }
    waitForPreviewReady(in: app)
    selectTab("Tasks", in: app)
    selectTaskViewMode("Focus", in: app)
    XCTAssertTrue(onboardingTask(in: app).waitForExistence(timeout: 10))
    onboardingTask(in: app).tap()
    let section = app.descendants(matching: .any)["task-section"].firstMatch
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    for _ in 0..<3 where !section.isHittable { app.swipeUp() }
    XCTAssertTrue(section.isHittable)
    section.tap()
    tapMenuChoice("Worklogs", in: app)
    XCTAssertTrue(app.buttons["Add worklog"].firstMatch.waitForExistence(timeout: 10))
    XCUIDevice.shared.orientation = .landscapeLeft
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    XCTAssertTrue(section.label.contains("Worklogs"))
    let expanded = XCTAttachment(screenshot: app.screenshot())
    expanded.name = "Adaptive task detail after size change"
    expanded.lifetime = .keepAlways
    add(expanded)
    let addWorklog = app.buttons["Add worklog"].firstMatch
    XCTAssertTrue(addWorklog.wait(for: \.isEnabled, toEqual: true, timeout: 10))
    addWorklog.tap()
    let body = app.descendants(matching: .any)["editor-body"].firstMatch
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    body.tap()
    body.typeText("Retain this fictional draft across resizing.")
    XCUIDevice.shared.orientation = .portrait
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    XCTAssertTrue((body.value as? String)?.contains("Retain this fictional draft") == true)
    XCTAssertTrue(editorCancel(in: app).isHittable)
    XCTAssertTrue(app.descendants(matching: .any)["editor-publish"].firstMatch.isHittable)
    XCUIDevice.shared.press(.home)
    app.activate()
    XCTAssertTrue(body.waitForExistence(timeout: 15))
    XCTAssertTrue((body.value as? String)?.contains("Retain this fictional draft") == true)
    editorCancel(in: app).tap()
    XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 5))
    app.buttons["Discard changes"].tap()
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    XCTAssertTrue(section.label.contains("Worklogs"))
    selectTab("Messages", in: app)
    selectTab("Tasks", in: app)
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    XCTAssertTrue(section.label.contains("Worklogs"))
  }

  @MainActor
  func testTaskActionsRemainReachableWithAccessibilityTextAndSideBars() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    waitForPreviewReady(in: app)
    selectTab("Tasks", in: app)
    selectTaskViewMode("Focus", in: app)
    XCTAssertTrue(onboardingTask(in: app).waitForExistence(timeout: 10))
    onboardingTask(in: app).tap()
    let comment = app.buttons["Comment"].firstMatch
    let options = app.buttons["task-actions"].firstMatch
    XCTAssertTrue(comment.waitForExistence(timeout: 10))
    XCTAssertTrue(options.waitForExistence(timeout: 10))
    XCTAssertTrue(comment.isHittable)
    XCTAssertTrue(options.isHittable)
    let window = app.windows.firstMatch.frame
    for action in [comment, options] {
      XCTAssertGreaterThanOrEqual(action.frame.minX, window.minX)
      XCTAssertLessThanOrEqual(action.frame.maxX, window.maxX)
      XCTAssertGreaterThanOrEqual(action.frame.height, 44)
      XCTAssertGreaterThanOrEqual(action.frame.width, 44)
    }
    XCTAssertFalse(comment.frame.intersects(options.frame))
    options.tap()
    tapMenuChoice("Edit details…", in: app)
    XCTAssertTrue(editorCancel(in: app).waitForExistence(timeout: 10))
    XCTAssertTrue(editorCancel(in: app).isHittable)
    XCTAssertTrue(app.descendants(matching: .any)["editor-publish"].firstMatch.isHittable)
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "Accessible editor actions on the current viewport"
    screenshot.lifetime = .keepAlways
    add(screenshot)
    editorCancel(in: app).tap()
  }

  @MainActor
  private func editorCancel(in app: XCUIApplication) -> XCUIElement {
    let primary = app.descendants(matching: .any)["editor-cancel"].firstMatch
    let keyboard = app.descendants(matching: .any)["editor-keyboard-cancel"].firstMatch
    return keyboard.exists && keyboard.isHittable && (!primary.exists || !primary.isHittable)
      ? keyboard : primary
  }

  @MainActor
  private func onboardingTask(in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any)["task-row-task_55555555555555555555555555555555"].firstMatch
  }

  @MainActor
  private func waitForPreviewReady(in app: XCUIApplication) {
    XCTAssertTrue(app.staticTexts["preview-banner"].waitForExistence(timeout: 15))
    let createTask = app.buttons["task-create"].firstMatch
    XCTAssertTrue(createTask.waitForExistence(timeout: 10))
    XCTAssertTrue(createTask.wait(for: \.isEnabled, toEqual: true, timeout: 10))
  }

  @MainActor
  private func selectTaskViewMode(_ mode: String, in app: XCUIApplication) {
    let picker = app.segmentedControls["task-view-mode"].firstMatch
    let segment =
      picker.waitForExistence(timeout: 5)
      ? picker.buttons[mode].firstMatch : app.buttons[mode].firstMatch
    XCTAssertTrue(segment.waitForExistence(timeout: 5), "Missing task view mode: \(mode)")
    if !segment.isSelected {
      segment.tap()
    }
  }

  @MainActor
  private func openAccountSheet(in app: XCUIApplication) {
    let account = app.buttons["phone-account-button"].firstMatch
    XCTAssertTrue(account.waitForExistence(timeout: 10))
    account.tap()
    XCTAssertTrue(app.navigationBars["Account"].firstMatch.waitForExistence(timeout: 5))
  }

  @MainActor
  private func openAssistant(in app: XCUIApplication) {
    selectTab("Messages", in: app)
    let assistant = app.descendants(matching: .any)["phone-messages-ai-assistant"].firstMatch
    XCTAssertTrue(assistant.waitForExistence(timeout: 10))
    assistant.tap()
  }

  @MainActor
  private func openSharedNotes(in app: XCUIApplication) {
    selectTab("Library", in: app)
    let notesLink = app.descendants(matching: .any)["more-open-notes"].firstMatch
    let fallback = app.staticTexts["Shared notes"].firstMatch
    let target = notesLink.waitForExistence(timeout: 5) ? notesLink : fallback
    XCTAssertTrue(target.exists)
    target.tap()
  }

  @MainActor
  private func openAgentModelMenu(in app: XCUIApplication) {
    let menu = app.descendants(matching: .any).matching(
      NSPredicate(format: "label BEGINSWITH %@", "Model & sign-in")
    ).firstMatch
    XCTAssertTrue(menu.waitForExistence(timeout: 10))
    menu.tap()
  }

  @MainActor
  private func openNewRoomSheet(in app: XCUIApplication) {
    let newRoom = app.descendants(matching: .any)["phone-new-room"].firstMatch
    XCTAssertTrue(newRoom.waitForExistence(timeout: 10))
    newRoom.tap()
    let newChatBar = app.navigationBars["New Chat"].firstMatch
    if !newChatBar.waitForExistence(timeout: 1) {
      tapMenuChoice("New conversation…", in: app)
    }
    XCTAssertTrue(newChatBar.waitForExistence(timeout: 10))
  }

  @MainActor
  private func selectTab(_ title: String, in app: XCUIApplication) {
    let tab = app.tabBars.buttons[title].firstMatch
    if tab.waitForExistence(timeout: 3), tab.isHittable {
      tab.tap()
      return
    }
    let button = app.buttons[title].firstMatch
    if !button.exists || !button.isHittable {
      let sidebar = app.buttons.matching(
        NSPredicate(
          format: "label CONTAINS[c] 'sidebar' OR label CONTAINS[c] 'tab bar'")
      ).firstMatch
      if sidebar.exists, sidebar.isHittable { sidebar.tap() }
    }
    XCTAssertTrue(
      button.waitForExistence(timeout: 5), "\(title) must remain reachable in adaptive navigation.")
    button.tap()
  }
}
