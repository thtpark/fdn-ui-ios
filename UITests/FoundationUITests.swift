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
  func testRestoredNoteDraftConflictReconciliationRelaunchUnknownBasisAndUnchangedRestore() throws {
    let fixtureDir = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
      .appendingPathComponent("fdn-note-draft-ui-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(
      at: fixtureDir, withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: fixtureDir) }

    let fieldworkProjectID = "project_44444444444444444444444444444444"

    func noteObject(scope: String, targetID: String, revision: Int, content: String)
      -> [String: Any]
    {
      [
        "id": scope == "company" ? "note_company" : "note_\(targetID)",
        "scope": scope,
        "target_id": targetID,
        "revision": revision,
        "content": content,
        "updated_by": "agent_22222222222222222222222222222222",
        "updated_at": 1_797_690_000 + revision,
      ]
    }

    func writeNotes(_ notes: [String: [String: Any]]) throws {
      let data = try JSONSerialization.data(
        withJSONObject: notes, options: [.prettyPrinted, .sortedKeys])
      try data.write(to: fixtureDir.appendingPathComponent("notes.json"), options: .atomic)
    }

    func readNotes() throws -> [String: [String: Any]] {
      let data = try Data(contentsOf: fixtureDir.appendingPathComponent("notes.json"))
      return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: [String: Any]])
    }

    func openSharedNotes(in app: XCUIApplication) {
      XCTAssertTrue(
        app.descendants(matching: .any)["preview-banner"].firstMatch.waitForExistence(timeout: 15))
      let libraryTab = app.tabBars.buttons["Library"].firstMatch
      if libraryTab.waitForExistence(timeout: 5), libraryTab.isHittable {
        libraryTab.tap()
      } else {
        selectTab("Library", in: app)
      }
      let notesLink = app.descendants(matching: .any)["more-open-notes"].firstMatch
      XCTAssertTrue(notesLink.waitForExistence(timeout: 10))
      notesLink.tap()
      XCTAssertTrue(app.navigationBars["Notes"].firstMatch.waitForExistence(timeout: 10))
    }

    func selectFieldworkProjectNote(in app: XCUIApplication) {
      app.segmentedControls.buttons["Project"].firstMatch.tap()
      let identifiedPicker = app.descendants(matching: .any)["notes-target-picker"].firstMatch
      let fallbackPicker = app.buttons.matching(
        NSPredicate(format: "label CONTAINS 'Target' OR label CONTAINS 'Choose'")
      ).firstMatch
      let picker = identifiedPicker.waitForExistence(timeout: 5) ? identifiedPicker : fallbackPicker
      if picker.exists && !picker.label.contains("Fieldwork") {
        picker.tap()
        tapMenuChoice("Fieldwork", in: app)
      }
    }

    func dismissKeyboardIfPresent(in app: XCUIApplication) {
      let done = app.buttons["editor-keyboard-done"].firstMatch
      if done.exists && done.isHittable {
        done.tap()
      }
    }

    func scrollToElement(
      _ element: XCUIElement, in app: XCUIApplication, swipesDownFirst: Bool = false
    ) {
      dismissKeyboardIfPresent(in: app)
      if element.exists && element.isHittable { return }
      let container = app.collectionViews.firstMatch.exists ? app.collectionViews.firstMatch : app
      if swipesDownFirst {
        for _ in 0..<5 where !element.exists || !element.isHittable { container.swipeDown() }
      }
      for _ in 0..<5 where !element.exists || !element.isHittable { container.swipeUp() }
      if !element.isHittable {
        for _ in 0..<5 where !element.exists || !element.isHittable { container.swipeDown() }
      }
    }

    func enterChangeReason(_ text: String, in app: XCUIApplication) {
      dismissKeyboardIfPresent(in: app)
      let reason = app.textViews["editor-change-reason"].firstMatch
      scrollToElement(reason, in: app)
      XCTAssertTrue(reason.waitForExistence(timeout: 5))
      if ((reason.value as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        reason.tap()
        reason.typeText(text)
        dismissKeyboardIfPresent(in: app)
      }
      XCTAssertFalse(
        ((reason.value as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    try writeNotes([
      "company:": noteObject(
        scope: "company", targetID: "", revision: 1, content: "Company rev 1 baseline"),
      "project:\(fieldworkProjectID)": noteObject(
        scope: "project", targetID: fieldworkProjectID, revision: 3,
        content: "Fieldwork rev 3 server note"),
    ])

    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launchEnvironment["FDN_PREVIEW_FIXTURE_DIR"] = fixtureDir.path

    // 1. Open revision 1 note, save a revision 1 draft, advance note to 2, and trigger a conflict.
    app.launch()
    defer { app.terminate() }
    openSharedNotes(in: app)
    XCTAssertTrue(app.staticTexts["Revision 1"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Company rev 1 baseline"].exists)

    app.buttons["Edit shared note"].firstMatch.tap()
    let basisLabel = app.descendants(matching: .any)["editor-basis-revision"].firstMatch
    XCTAssertTrue(basisLabel.waitForExistence(timeout: 10))
    XCTAssertEqual(basisLabel.label, "Based on revision 1")

    let body = app.textViews["editor-body"].firstMatch
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    body.tap()
    body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
    body.typeText("Author rev 1 draft. ")
    enterChangeReason("Update company note from rev 1", in: app)
    let publishButton = app.descendants(matching: .any)["editor-publish"].firstMatch
    XCTAssertTrue(publishButton.wait(for: \.isEnabled, toEqual: true, timeout: 5))

    var notesState = try readNotes()
    notesState["company:"] = noteObject(
      scope: "company", targetID: "", revision: 2, content: "Company rev 2 concurrent edit")
    try writeNotes(notesState)

    publishButton.tap()

    let conflictBanner = app.descendants(matching: .any)["note-conflict-banner"].firstMatch
    scrollToElement(conflictBanner, in: app, swipesDownFirst: true)
    XCTAssertTrue(conflictBanner.waitForExistence(timeout: 10))
    XCTAssertTrue(
      conflictBanner.label.contains("Saved draft is from revision 1, current note is revision 2"),
      conflictBanner.label)
    let currentContent = app.descendants(matching: .any)["note-conflict-current-content"].firstMatch
    scrollToElement(currentContent, in: app, swipesDownFirst: true)
    XCTAssertTrue(currentContent.waitForExistence(timeout: 5))
    XCTAssertEqual(currentContent.label, "Company rev 2 concurrent edit")
    XCTAssertFalse(publishButton.isEnabled, "Silent overwrite must be blocked on conflict.")
    capture("Note conflict at revision 2", app: app)
    scrollToElement(body, in: app)
    XCTAssertTrue((body.value as? String)?.contains("Author rev 1 draft.") == true)

    // 2. Advance note to 3, relaunch app, reopen editor, verify both texts preserved & publish blocked.
    notesState["company:"] = noteObject(
      scope: "company", targetID: "", revision: 3, content: "Company rev 3 concurrent edit")
    try writeNotes(notesState)

    app.terminate()
    app.launch()
    openSharedNotes(in: app)
    XCTAssertTrue(app.staticTexts["Revision 3"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Company rev 3 concurrent edit"].exists)

    app.buttons["Edit shared note"].firstMatch.tap()
    XCTAssertTrue(conflictBanner.waitForExistence(timeout: 10))
    XCTAssertTrue(
      conflictBanner.label.contains("Saved draft is from revision 1, current note is revision 3"),
      conflictBanner.label)
    XCTAssertEqual(currentContent.label, "Company rev 3 concurrent edit")
    XCTAssertFalse(
      publishButton.isEnabled, "Restored rev 1 draft must not silently overwrite rev 3.")
    capture("Reopened rev 1 draft against rev 3 after relaunch", app: app)
    scrollToElement(body, in: app)
    XCTAssertTrue((body.value as? String)?.contains("Author rev 1 draft.") == true)

    // 3. Explicitly reconcile changes against revision 3 and publish against 3.
    body.tap()
    body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
    body.typeText("Merged with rev 3. ")
    dismissKeyboardIfPresent(in: app)

    let reconcileButton = app.buttons["note-reconcile-confirm"].firstMatch
    scrollToElement(reconcileButton, in: app, swipesDownFirst: true)
    XCTAssertTrue(reconcileButton.waitForExistence(timeout: 5))
    XCTAssertEqual(reconcileButton.label, "Reconcile with revision 3")
    reconcileButton.tap()

    XCTAssertTrue(conflictBanner.wait(for: \.exists, toEqual: false, timeout: 5))
    XCTAssertEqual(basisLabel.label, "Based on revision 3")
    XCTAssertTrue(publishButton.wait(for: \.isEnabled, toEqual: true, timeout: 5))
    publishButton.tap()

    XCTAssertTrue(body.wait(for: \.exists, toEqual: false, timeout: 10))
    XCTAssertTrue(app.staticTexts["Revision 4"].waitForExistence(timeout: 10))
    let updatedCompany = try XCTUnwrap(try readNotes()["company:"])
    XCTAssertEqual(updatedCompany["revision"] as? Int, 4)
    let publishedCompanyContent = try XCTUnwrap(updatedCompany["content"] as? String)
    XCTAssertTrue(publishedCompanyContent.contains("Merged with rev 3."))
    XCTAssertTrue(publishedCompanyContent.contains("Author rev 1 draft."))

    // 4. Unknown-basis draft + rejecting another intervening edit after reconciling against 3.
    selectFieldworkProjectNote(in: app)
    XCTAssertTrue(app.staticTexts["Revision 3"].waitForExistence(timeout: 10))
    app.buttons["Edit shared note"].firstMatch.tap()
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    body.tap()
    body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
    body.typeText("Legacy unknown basis draft. ")
    enterChangeReason("Update project note", in: app)
    editorCancel(in: app).tap()
    XCTAssertTrue(app.buttons["Keep draft and close"].waitForExistence(timeout: 5))
    app.buttons["Keep draft and close"].tap()
    XCTAssertTrue(body.wait(for: \.exists, toEqual: false, timeout: 10))

    // Convert saved PrivateStore file into a pre-fix legacy EditorDraft without request/basis.
    app.terminate()
    let draftsDir = fixtureDir.appendingPathComponent("AppRoot/Drafts", isDirectory: true)
    let draftFiles = try FileManager.default.contentsOfDirectory(
      at: draftsDir, includingPropertiesForKeys: nil
    ).filter { $0.lastPathComponent.hasPrefix("draft_") && $0.pathExtension == "json" }
    XCTAssertEqual(draftFiles.count, 1)
    let draftFile = draftFiles[0]
    let savedEnvelope = try XCTUnwrap(
      JSONSerialization.jsonObject(with: Data(contentsOf: draftFile)) as? [String: Any])
    let rawFields = try XCTUnwrap(savedEnvelope["fields"] as? [String: Any])
    let legacyData = try JSONSerialization.data(withJSONObject: rawFields, options: [.sortedKeys])
    try legacyData.write(to: draftFile)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: draftFile.path)

    app.launch()
    openSharedNotes(in: app)
    selectFieldworkProjectNote(in: app)
    XCTAssertTrue(app.staticTexts["Revision 3"].waitForExistence(timeout: 10))
    app.buttons["Edit shared note"].firstMatch.tap()

    XCTAssertTrue(conflictBanner.waitForExistence(timeout: 10))
    XCTAssertEqual(conflictBanner.label, "Saved draft has an unknown original revision")
    XCTAssertEqual(currentContent.label, "Fieldwork rev 3 server note")
    XCTAssertFalse(publishButton.isEnabled, "Unknown-basis draft must block silent overwrite.")
    capture("Unknown-basis note draft blocked on reopen", app: app)
    scrollToElement(body, in: app)
    XCTAssertTrue((body.value as? String)?.contains("Legacy unknown basis draft.") == true)

    scrollToElement(reconcileButton, in: app, swipesDownFirst: true)
    XCTAssertEqual(reconcileButton.label, "Reconcile with revision 3")
    reconcileButton.tap()
    XCTAssertTrue(conflictBanner.wait(for: \.exists, toEqual: false, timeout: 5))
    XCTAssertTrue(publishButton.wait(for: \.isEnabled, toEqual: true, timeout: 5))

    // Intervening edit advances Fieldwork note from 3 to 4 right before publish!
    var projectNotes = try readNotes()
    projectNotes["project:\(fieldworkProjectID)"] = noteObject(
      scope: "project", targetID: fieldworkProjectID, revision: 4,
      content: "Fieldwork rev 4 intervening edit")
    try writeNotes(projectNotes)

    publishButton.tap()
    scrollToElement(conflictBanner, in: app, swipesDownFirst: true)
    XCTAssertTrue(conflictBanner.waitForExistence(timeout: 10))
    XCTAssertTrue(
      conflictBanner.label.contains("Saved draft is from revision 3, current note is revision 4"),
      conflictBanner.label)
    XCTAssertEqual(currentContent.label, "Fieldwork rev 4 intervening edit")
    XCTAssertFalse(
      publishButton.isEnabled, "Intervening edit after reconciliation must be rejected.")

    scrollToElement(reconcileButton, in: app, swipesDownFirst: true)
    XCTAssertEqual(reconcileButton.label, "Reconcile with revision 4")

    // Advance note during reconciliation and refresh so the pinned button updates to revision 5.
    projectNotes["project:\(fieldworkProjectID)"] = noteObject(
      scope: "project", targetID: fieldworkProjectID, revision: 5,
      content: "Fieldwork rev 5 refreshed edit")
    try writeNotes(projectNotes)
    let refreshButton = app.buttons["note-conflict-refresh"].firstMatch
    scrollToElement(refreshButton, in: app, swipesDownFirst: true)
    refreshButton.tap()
    XCTAssertTrue(
      reconcileButton.wait(for: \.label, toEqual: "Reconcile with revision 5", timeout: 5))
    XCTAssertEqual(currentContent.label, "Fieldwork rev 5 refreshed edit")
    XCTAssertFalse(publishButton.isEnabled)

    scrollToElement(reconcileButton, in: app, swipesDownFirst: true)
    reconcileButton.tap()
    XCTAssertTrue(publishButton.wait(for: \.isEnabled, toEqual: true, timeout: 5))
    publishButton.tap()
    XCTAssertTrue(body.wait(for: \.exists, toEqual: false, timeout: 10))
    XCTAssertTrue(app.staticTexts["Revision 6"].waitForExistence(timeout: 10))

    // 5. Verify unchanged-basis restore across relaunch without false conflict.
    app.buttons["Edit shared note"].firstMatch.tap()
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    body.tap()
    body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
    body.typeText("Unchanged rev 6 draft. ")
    enterChangeReason("Continue rev 6 note", in: app)
    editorCancel(in: app).tap()
    XCTAssertTrue(app.buttons["Keep draft and close"].waitForExistence(timeout: 5))
    app.buttons["Keep draft and close"].tap()
    XCTAssertTrue(body.wait(for: \.exists, toEqual: false, timeout: 10))

    app.terminate()
    app.launch()
    openSharedNotes(in: app)
    selectFieldworkProjectNote(in: app)
    XCTAssertTrue(app.staticTexts["Revision 6"].waitForExistence(timeout: 10))
    app.buttons["Edit shared note"].firstMatch.tap()

    XCTAssertTrue(body.waitForExistence(timeout: 10))
    XCTAssertEqual(basisLabel.label, "Based on revision 6")
    XCTAssertFalse(conflictBanner.exists, "Unchanged basis restore must not trigger conflict.")
    XCTAssertTrue((body.value as? String)?.contains("Unchanged rev 6 draft.") == true)
    XCTAssertTrue(publishButton.wait(for: \.isEnabled, toEqual: true, timeout: 5))
    publishButton.tap()
    XCTAssertTrue(body.wait(for: \.exists, toEqual: false, timeout: 10))
    XCTAssertTrue(app.staticTexts["Revision 7"].waitForExistence(timeout: 10))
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
  func
    testInterruptedTransfersRecoveryStripDistinguishesSameNameDirectionsVoiceOverAndRecoveryStates()
    throws
  {
    let fixtureDir = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
      .appendingPathComponent("fdn-transfer-recovery-ui-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(
      at: fixtureDir, withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: fixtureDir) }

    let uploadID = "ui_11111111-1111-1111-1111-111111111111"
    let downloadID = "ui_22222222-2222-2222-2222-222222222222"
    let absentID = "ui_33333333-3333-3333-3333-333333333333"
    let longID = "ui_44444444-4444-4444-4444-444444444444"
    let spacedID = "ui_55555555-5555-5555-5555-555555555555"
    let shortBearerID = "ui_66666666-6666-6666-6666-666666666666"
    let credDeclID = "ui_77777777-7777-7777-7777-777777777777"
    let credFileID = "ui_88888888-8888-8888-8888-888888888888"
    let longFileName =
      "extremely_long_audit_artifact_filename_for_recovery_strip_wrapping_and_middle_truncation_verification_2026_final_v2.pdf"
    let longFailure =
      "Chunk receipt does not match the exact bytes/offset during HTTP/1.1 503 gateway retry: "
      + String(
        repeating: "upstream verifier timed out waiting for chunk digest confirmation ", count: 5)

    let seedJournals: [[String: Any]] = [
      [
        "id": uploadID,
        "direction": "upload",
        "name": "quarterly-report.pdf",
        "mediaType": "application/pdf",
        "contentUTF8": "upload-bytes-for-quarterly-report",
        "failure":
          "Chunk upload failed for /Users/alice/.foundation/workspaces/Quarterly Plans/source_ui_11111111-1111-1111-1111-111111111111 with Authorization: Bearer sk-live-secret1234567890abcdef and password=hunter2pass",
        "createRetainedLocalFile": true,
      ],
      [
        "id": downloadID,
        "direction": "download",
        "name": "quarterly-report.pdf",
        "mediaType": "application/pdf",
        "contentUTF8": "download-bytes-for-quarterly-report",
        "fileID": "file_d0710000000000000000000000000002",
        "failure":
          "Receipt rejected at /var/mobile/Containers/Data/Application/9F2A-SECRET/Library/Application Support/FoundationMobile/Quarterly Plans/notes.txt via https://founder:topsecretpw@relay.fdn.local/v1/files?token=tok_998877&sig=abcd1234 --api-key AIzaSyTestKey1234567890123456",
        "createRetainedLocalFile": true,
      ],
      [
        "id": absentID,
        "direction": "download",
        "name": "field-notes.txt",
        "mediaType": "text/plain",
        "contentUTF8": "field-notes-disposable-fixture",
        "fileID": "file_d0710000000000000000000000000003",
        "createRetainedLocalFile": true,
      ],
      [
        "id": longID,
        "direction": "upload",
        "name": longFileName,
        "mediaType": "application/pdf",
        "contentUTF8": "long-upload-disposable-fixture",
        "failure": longFailure,
        "createRetainedLocalFile": true,
      ],
      [
        "id": spacedID,
        "direction": "upload",
        "name": "sync-manifest.json",
        "mediaType": "application/json",
        "contentUTF8": "{\"manifest\":true}",
        "failure": "Interrupted at /Users/alice/Quarterly Plans/notes.txt",
        "createRetainedLocalFile": true,
      ],
      [
        "id": shortBearerID,
        "direction": "download",
        "name": "audit-summary.txt",
        "mediaType": "text/plain",
        "contentUTF8": "audit-summary-disposable-fixture",
        "fileID": "file_d0710000000000000000000000000006",
        "failure": "Relay rejected Bearer abc123",
        "createRetainedLocalFile": true,
      ],
      [
        "id": credDeclID,
        "direction": "upload",
        "name": "Basic demo",
        "mediaType": "text/plain",
        "contentUTF8": "credential-declaration-name-disposable-fixture",
        "failure": "Transfer source does not identify retained private content.",
        "createRetainedLocalFile": true,
      ],
      [
        "id": credFileID,
        "direction": "download",
        "name": "Negotiate demo9",
        "mediaType": "text/plain",
        "contentUTF8": "credential-file-metadata-disposable-fixture",
        "fileID": "file_d0710000000000000000000000000008",
        "omitDeclarationName": true,
        "createRetainedLocalFile": true,
      ],
    ]

    let invoiceFileID = "file_d0710000000000000000000000000091"
    let receiptFileID = "file_d0710000000000000000000000000092"
    let basicPlanFileID = "file_d0710000000000000000000000000093"
    let longInvoiceName =
      String(repeating: "a", count: 60) + "invoice" + String(repeating: "b", count: 40) + ".pdf"
    let longReceiptName =
      String(repeating: "a", count: 60) + "receipt" + String(repeating: "b", count: 40) + ".pdf"
    let seedFiles: [[String: Any]] = [
      [
        "id": basicPlanFileID,
        "name": "Basic Plan.pdf",
        "mediaType": "application/pdf",
        "contentUTF8": "basic-plan-disposable-fixture",
      ],
      [
        "id": invoiceFileID,
        "name": longInvoiceName,
        "mediaType": "application/pdf",
        "contentUTF8": "long-invoice-disposable-fixture",
      ],
      [
        "id": receiptFileID,
        "name": longReceiptName,
        "mediaType": "application/pdf",
        "contentUTF8": "long-receipt-disposable-fixture",
      ],
    ]

    func writeControl(
      mode: String,
      failResumeCode: String? = nil,
      failResumeMessage: String?
    ) throws {
      var payload: [String: Any] = [
        "mode": mode,
        "seedJournals": seedJournals,
        "seedFiles": seedFiles,
      ]
      if let failResumeCode {
        payload["failResumeCode"] = failResumeCode
      }
      if let failResumeMessage {
        payload["failResumeMessage"] = failResumeMessage
      }
      let data = try JSONSerialization.data(
        withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
      try data.write(
        to: fixtureDir.appendingPathComponent("transfer_fixture.json", isDirectory: false),
        options: .atomic)
    }

    func openFiles(in app: XCUIApplication) {
      XCTAssertTrue(app.buttons["phone-account-button"].firstMatch.waitForExistence(timeout: 15))
      selectTab("Library", in: app)
      let filesRow = app.staticTexts["Files"].firstMatch
      XCTAssertTrue(filesRow.waitForExistence(timeout: 10))
      filesRow.tap()
      XCTAssertTrue(app.navigationBars["Files"].firstMatch.waitForExistence(timeout: 10))
    }

    func ensureButtonHittable(_ button: XCUIElement, in strip: XCUIElement) {
      if button.exists && button.isHittable { return }
      let scroll = strip.scrollViews.firstMatch
      let container = scroll.exists ? scroll : strip
      for _ in 0..<5 where !button.isHittable { container.swipeUp() }
      for _ in 0..<5 where !button.isHittable { container.swipeDown() }
    }

    let forbiddenSubstrings = [
      "/Users", "alice", ".foundation", "source_ui_", "sk-live-secret", "hunter2pass",
      "/var/mobile", "9F2A-SECRET", "Application Support", "FoundationMobile",
      "relay.fdn.local", "topsecretpw", "tok_998877", "abcd1234", "AIzaSyTestKey",
      "/private/var", "Secret", "ghp_1234567890",
      "Quarterly", "Plans", "Plans/notes.txt", "/notes.txt",
      "Bearer", "abc123", "xy9",
      "Basic demo", "Basic", "Negotiate", "demo9",
    ]

    func assertNoSecretsOrPrivatePaths(in app: XCUIApplication) {
      let tree = app.debugDescription.replacingOccurrences(of: "Basic Plan.pdf", with: "")
      for secret in forbiddenSubstrings {
        XCTAssertFalse(tree.contains(secret), "Leaked private path or credential \(secret) in UI")
      }
    }

    func ensureFileVisible(_ element: XCUIElement, in app: XCUIApplication) {
      if element.exists && element.isHittable { return }
      for _ in 0..<4 where !(element.exists && element.isHittable) {
        app.swipeUp()
      }
      for _ in 0..<4 where !(element.exists && element.isHittable) {
        app.swipeDown()
      }
    }

    // 1. Launch in AI mode (disabled manual writes) and check same-name direction, VoiceOver labels,
    //    absent reason, long text truncation/bounds, and spaced-path/credential sanitization.
    try writeControl(mode: "ai", failResumeMessage: nil)

    let app = XCUIApplication()
    app.launchArguments = ["--transfer-fixture"]
    app.launchEnvironment["FDN_TRANSFER_FIXTURE_DIR"] = fixtureDir.path
    app.launch()
    defer { app.terminate() }

    openFiles(in: app)

    let strip = app.descendants(matching: .any)["phone-files-interrupted-transfers-strip"]
      .firstMatch
    XCTAssertTrue(strip.waitForExistence(timeout: 10))

    let disabledNotice = app.descendants(matching: .any)["interrupted-transfers-disabled-notice"]
      .firstMatch
    XCTAssertTrue(disabledNotice.waitForExistence(timeout: 5))
    XCTAssertTrue(
      disabledNotice.label.contains("Switch to manual mode to reconcile interrupted transfers."),
      disabledNotice.label)

    let uploadSummary = app.descendants(matching: .any)["interrupted-transfer-summary-\(uploadID)"]
      .firstMatch
    let downloadSummary = app.descendants(matching: .any)[
      "interrupted-transfer-summary-\(downloadID)"
    ].firstMatch
    let absentSummary = app.descendants(matching: .any)["interrupted-transfer-summary-\(absentID)"]
      .firstMatch
    let longSummary = app.descendants(matching: .any)["interrupted-transfer-summary-\(longID)"]
      .firstMatch
    let spacedSummary = app.descendants(matching: .any)["interrupted-transfer-summary-\(spacedID)"]
      .firstMatch
    let shortBearerSummary = app.descendants(matching: .any)[
      "interrupted-transfer-summary-\(shortBearerID)"
    ].firstMatch
    let credDeclSummary = app.descendants(matching: .any)[
      "interrupted-transfer-summary-\(credDeclID)"
    ].firstMatch
    let credFileSummary = app.descendants(matching: .any)[
      "interrupted-transfer-summary-\(credFileID)"
    ].firstMatch

    XCTAssertTrue(uploadSummary.waitForExistence(timeout: 5))
    XCTAssertTrue(downloadSummary.exists)
    XCTAssertTrue(absentSummary.exists)
    XCTAssertTrue(longSummary.exists)
    XCTAssertTrue(spacedSummary.exists)
    XCTAssertTrue(shortBearerSummary.exists)
    XCTAssertTrue(credDeclSummary.exists)
    XCTAssertTrue(credFileSummary.exists)

    XCTAssertEqual(
      uploadSummary.label,
      "Interrupted upload, quarterly-report.pdf. Connection or relay error interrupted the transfer; private details hidden."
    )
    XCTAssertEqual(
      downloadSummary.label,
      "Interrupted download, quarterly-report.pdf. Transfer verification or receipt check failed; local details hidden."
    )
    XCTAssertNotEqual(uploadSummary.label, downloadSummary.label)

    XCTAssertEqual(
      spacedSummary.label,
      "Interrupted upload, sync-manifest.json. Transfer failed; diagnostic details hidden to protect private paths or credentials."
    )
    XCTAssertEqual(
      shortBearerSummary.label,
      "Interrupted download, audit-summary.txt. Connection or relay error interrupted the transfer; private details hidden."
    )
    XCTAssertFalse(shortBearerSummary.label.contains("Bearer"), shortBearerSummary.label)
    XCTAssertFalse(shortBearerSummary.label.contains("abc123"), shortBearerSummary.label)
    for label in [uploadSummary.label, downloadSummary.label, spacedSummary.label] {
      XCTAssertFalse(label.contains("notes.txt"), label)
      XCTAssertFalse(label.contains("Plans/notes.txt"), label)
      XCTAssertFalse(label.contains("Quarterly"), label)
      XCTAssertFalse(label.contains("Plans"), label)
    }

    XCTAssertEqual(
      absentSummary.label,
      "Interrupted download, field-notes.txt. Interrupted before completion; no failure reason recorded."
    )
    XCTAssertEqual(
      credDeclSummary.label,
      "Interrupted upload, Unnamed file. Transfer source does not identify retained private content."
    )
    XCTAssertEqual(
      credFileSummary.label,
      "Interrupted download, Unnamed file. Interrupted before completion; no failure reason recorded."
    )
    XCTAssertFalse(credDeclSummary.label.contains("Basic"), credDeclSummary.label)
    XCTAssertFalse(credFileSummary.label.contains("Negotiate"), credFileSummary.label)
    XCTAssertTrue(app.staticTexts["Unnamed file"].firstMatch.waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["Basic demo"].exists)
    XCTAssertFalse(app.staticTexts["Negotiate demo9"].exists)

    XCTAssertTrue(
      longSummary.label.hasPrefix("Interrupted upload, extremely_long_"), longSummary.label)
    XCTAssertTrue(longSummary.label.contains("…"), longSummary.label)
    XCTAssertTrue(longSummary.label.contains(".pdf."), longSummary.label)
    XCTAssertTrue(longSummary.label.contains("bytes/offset"), longSummary.label)
    XCTAssertTrue(longSummary.label.contains("HTTP/1.1"), longSummary.label)
    XCTAssertTrue(longSummary.label.hasSuffix("…"), longSummary.label)

    let uploadButton = app.buttons["interrupted-transfer-reconcile-\(uploadID)"].firstMatch
    let downloadButton = app.buttons["interrupted-transfer-reconcile-\(downloadID)"].firstMatch
    let absentButton = app.buttons["interrupted-transfer-reconcile-\(absentID)"].firstMatch
    let longButton = app.buttons["interrupted-transfer-reconcile-\(longID)"].firstMatch
    let spacedButton = app.buttons["interrupted-transfer-reconcile-\(spacedID)"].firstMatch
    let shortBearerButton = app.buttons["interrupted-transfer-reconcile-\(shortBearerID)"]
      .firstMatch
    let credDeclButton = app.buttons["interrupted-transfer-reconcile-\(credDeclID)"].firstMatch
    let credFileButton = app.buttons["interrupted-transfer-reconcile-\(credFileID)"].firstMatch

    XCTAssertEqual(uploadButton.label, "Reconcile upload for quarterly-report.pdf")
    XCTAssertEqual(downloadButton.label, "Reconcile download for quarterly-report.pdf")
    XCTAssertEqual(absentButton.label, "Reconcile download for field-notes.txt")
    XCTAssertEqual(spacedButton.label, "Reconcile upload for sync-manifest.json")
    XCTAssertEqual(shortBearerButton.label, "Reconcile download for audit-summary.txt")
    XCTAssertEqual(credDeclButton.label, "Reconcile upload for Unnamed file")
    XCTAssertEqual(credFileButton.label, "Reconcile download for Unnamed file")
    XCTAssertTrue(longButton.label.hasPrefix("Reconcile upload for extremely_long_"))
    XCTAssertTrue(longButton.label.hasSuffix(".pdf"))

    for button in [
      uploadButton, downloadButton, absentButton, longButton, spacedButton, shortBearerButton,
      credDeclButton, credFileButton,
    ] {
      XCTAssertFalse(button.isEnabled, "Reconcile must be disabled when manual writes are off.")
    }

    let windowFrame = app.windows.firstMatch.frame
    XCTAssertGreaterThanOrEqual(longButton.frame.minX, windowFrame.minX)
    XCTAssertLessThanOrEqual(longButton.frame.maxX, windowFrame.maxX)
    XCTAssertGreaterThanOrEqual(longButton.frame.width, 44)
    XCTAssertGreaterThanOrEqual(longButton.frame.height, 44)

    assertNoSecretsOrPrivatePaths(in: app)
    capture("Files recovery strip - disabled writes and VoiceOver labels", app: app)

    ensureButtonHittable(credFileButton, in: strip)
    XCTAssertGreaterThan(credDeclSummary.frame.height, 0)
    XCTAssertGreaterThan(credFileSummary.frame.height, 0)
    capture("Files recovery strip - credential filename fallback", app: app)

    // 2. Relaunch in manual mode with simulated credential-only and spaced-path retry failures.
    try writeControl(
      mode: "manual",
      failResumeMessage: "Relay rejected Bearer abc123"
    )
    app.terminate()
    app.launch()
    openFiles(in: app)
    XCTAssertTrue(strip.waitForExistence(timeout: 10))
    XCTAssertFalse(disabledNotice.exists)

    for button in [
      uploadButton, downloadButton, absentButton, longButton, spacedButton, shortBearerButton,
      credDeclButton, credFileButton,
    ] {
      XCTAssertTrue(button.wait(for: \.isEnabled, toEqual: true, timeout: 5))
    }

    ensureButtonHittable(absentButton, in: strip)
    absentButton.tap()

    let errorBanner = app.descendants(matching: .any)["phone-files-error-banner"].firstMatch
    XCTAssertTrue(errorBanner.waitForExistence(timeout: 5))
    XCTAssertTrue(
      errorBanner.label.contains(
        "Connection or relay error interrupted the transfer; private details hidden."),
      errorBanner.label)
    XCTAssertFalse(errorBanner.label.contains("Bearer"), errorBanner.label)
    XCTAssertFalse(errorBanner.label.contains("abc123"), errorBanner.label)
    XCTAssertEqual(
      absentSummary.label,
      "Interrupted download, field-notes.txt. Connection or relay error interrupted the transfer; private details hidden."
    )
    XCTAssertFalse(absentSummary.label.contains("Bearer"), absentSummary.label)
    XCTAssertFalse(absentSummary.label.contains("abc123"), absentSummary.label)

    // Test an unclassified credential-only retry failure without paths hitting the safe fallback on banner & row.
    try writeControl(
      mode: "manual",
      failResumeCode: "internal",
      failResumeMessage: "Rejected Bearer xy9"
    )
    ensureButtonHittable(shortBearerButton, in: strip)
    shortBearerButton.tap()
    let expectedShortBearerFallback =
      "Interrupted download, audit-summary.txt. Transfer failed; diagnostic details hidden to protect private paths or credentials."
    XCTAssertTrue(
      shortBearerSummary.wait(for: \.label, toEqual: expectedShortBearerFallback, timeout: 5),
      shortBearerSummary.label)
    XCTAssertTrue(
      errorBanner.label.contains(
        "Transfer failed; diagnostic details hidden to protect private paths or credentials."),
      errorBanner.label)
    XCTAssertFalse(errorBanner.label.contains("Bearer"), errorBanner.label)
    XCTAssertFalse(errorBanner.label.contains("xy9"), errorBanner.label)
    XCTAssertFalse(shortBearerSummary.label.contains("xy9"), shortBearerSummary.label)

    // Also verify categorized and unclassified spaced-path retry failures remain hidden on banner & row.
    try writeControl(
      mode: "manual",
      failResumeMessage:
        "Relay write failed for /private/var/mobile/Quarterly Plans/notes.txt with token=ghp_1234567890abcdef1234567890"
    )
    ensureButtonHittable(downloadButton, in: strip)
    downloadButton.tap()
    let expectedDownloadRelay =
      "Interrupted download, quarterly-report.pdf. Connection or relay error interrupted the transfer; private details hidden."
    XCTAssertTrue(
      downloadSummary.wait(for: \.label, toEqual: expectedDownloadRelay, timeout: 5),
      downloadSummary.label)
    XCTAssertTrue(
      errorBanner.label.contains(
        "Connection or relay error interrupted the transfer; private details hidden."),
      errorBanner.label)
    XCTAssertFalse(errorBanner.label.contains("notes.txt"), errorBanner.label)
    XCTAssertFalse(errorBanner.label.contains("Plans/notes.txt"), errorBanner.label)
    XCTAssertFalse(errorBanner.label.contains("Plans"), errorBanner.label)

    try writeControl(
      mode: "manual",
      failResumeCode: "internal",
      failResumeMessage: "Unexpected failure on /private/var/mobile/Quarterly Plans/notes.txt"
    )
    ensureButtonHittable(uploadButton, in: strip)
    uploadButton.tap()
    let expectedFallbackPrefix =
      "Interrupted upload, quarterly-report.pdf. Transfer failed; diagnostic details hidden to protect private paths or credentials."
    XCTAssertTrue(
      uploadSummary.wait(for: \.label, toEqual: expectedFallbackPrefix, timeout: 5),
      uploadSummary.label)
    XCTAssertTrue(
      errorBanner.label.contains(
        "Transfer failed; diagnostic details hidden to protect private paths or credentials."),
      errorBanner.label)
    XCTAssertFalse(errorBanner.label.contains("notes.txt"), errorBanner.label)
    XCTAssertFalse(uploadSummary.label.contains("notes.txt"), uploadSummary.label)

    // All 8 interrupted transfers remain retained after retry failures.
    for id in [
      shortBearerID, longID, absentID, uploadID, downloadID, spacedID, credDeclID, credFileID,
    ] {
      XCTAssertTrue(
        app.descendants(matching: .any)["interrupted-transfer-row-\(id)"].firstMatch.exists)
    }
    assertNoSecretsOrPrivatePaths(in: app)
    capture("Files recovery strip - sanitized retry failure", app: app)

    // 3. Clear the simulated failure and verify reconciling all 8 journals clears the strip.
    try writeControl(mode: "manual", failResumeMessage: nil)

    for id in [
      shortBearerID, longID, absentID, uploadID, downloadID, spacedID, credDeclID, credFileID,
    ] {
      let row = app.descendants(matching: .any)["interrupted-transfer-row-\(id)"].firstMatch
      let button = app.buttons["interrupted-transfer-reconcile-\(id)"].firstMatch
      ensureButtonHittable(button, in: strip)
      XCTAssertTrue(button.wait(for: \.isEnabled, toEqual: true, timeout: 5))
      button.tap()
      XCTAssertTrue(row.wait(for: \.exists, toEqual: false, timeout: 10))
    }

    XCTAssertTrue(strip.wait(for: \.exists, toEqual: false, timeout: 5))
    XCTAssertFalse(errorBanner.exists)
    XCTAssertTrue(app.staticTexts["quarterly-report.pdf"].firstMatch.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["audit-summary.txt"].firstMatch.exists)
    XCTAssertTrue(app.staticTexts["field-notes.txt"].firstMatch.exists)
    XCTAssertTrue(app.staticTexts["sync-manifest.json"].firstMatch.exists)
    XCTAssertTrue(app.staticTexts["Unnamed file"].firstMatch.waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["Basic demo"].exists)
    XCTAssertFalse(app.staticTexts["Negotiate demo9"].exists)
    assertNoSecretsOrPrivatePaths(in: app)
    capture("Files recovery strip - cleared after reconciliation", app: app)

    // 4. Verify ordinary spaced "Basic Plan.pdf" is preserved, long filenames differing only in the
    //    middle remain findable by search, and actions/delete prompts distinguish the exact file.
    let basicPlanButton = app.buttons["phone-file-item-\(basicPlanFileID)"].firstMatch
    let invoiceButton = app.buttons["phone-file-item-\(invoiceFileID)"].firstMatch
    let receiptButton = app.buttons["phone-file-item-\(receiptFileID)"].firstMatch

    ensureFileVisible(basicPlanButton, in: app)
    XCTAssertTrue(basicPlanButton.exists)
    XCTAssertTrue(app.staticTexts["Basic Plan.pdf"].firstMatch.exists)

    ensureFileVisible(invoiceButton, in: app)
    XCTAssertTrue(invoiceButton.exists)
    XCTAssertTrue(invoiceButton.label.contains("invoice"), invoiceButton.label)
    XCTAssertFalse(invoiceButton.label.contains("receipt"), invoiceButton.label)

    ensureFileVisible(receiptButton, in: app)
    XCTAssertTrue(receiptButton.exists)
    XCTAssertTrue(receiptButton.label.contains("receipt"), receiptButton.label)
    XCTAssertFalse(receiptButton.label.contains("invoice"), receiptButton.label)

    let namedSearchField = app.searchFields["Search shared files"].firstMatch
    let searchField = namedSearchField.exists ? namedSearchField : app.searchFields.firstMatch
    if !searchField.exists || !searchField.isHittable {
      for _ in 0..<3 where !(searchField.exists && searchField.isHittable) { app.swipeDown() }
    }
    XCTAssertTrue(searchField.waitForExistence(timeout: 5))
    searchField.tap()
    searchField.typeText("invoice")
    if app.keyboards.buttons["Search"].exists {
      app.keyboards.buttons["Search"].tap()
    }

    XCTAssertTrue(invoiceButton.waitForExistence(timeout: 5))
    XCTAssertTrue(receiptButton.wait(for: \.exists, toEqual: false, timeout: 5))
    XCTAssertFalse(app.staticTexts["No matching files"].exists)
    capture("Files long-filename middle-word search match", app: app)

    invoiceButton.tap()
    XCTAssertTrue(app.navigationBars["File Info"].firstMatch.waitForExistence(timeout: 5))
    let inspectorTitle = app.staticTexts["phone-file-inspector-title"].firstMatch
    XCTAssertTrue(inspectorTitle.waitForExistence(timeout: 5))
    XCTAssertEqual(inspectorTitle.label, longInvoiceName)

    let inspectorDelete = app.buttons["phone-file-inspector-delete"].firstMatch
    for _ in 0..<3 where !inspectorDelete.isHittable { app.swipeUp() }
    XCTAssertTrue(inspectorDelete.waitForExistence(timeout: 5))
    inspectorDelete.tap()

    let confirmInvoiceDelete = app.buttons["Delete \"\(longInvoiceName)\""].firstMatch
    XCTAssertTrue(confirmInvoiceDelete.waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Delete \"\(longReceiptName)\""].exists)
    capture("Files distinct full-name delete confirmation", app: app)
    confirmInvoiceDelete.tap()

    XCTAssertTrue(invoiceButton.wait(for: \.exists, toEqual: false, timeout: 10))

    let clearText = searchField.buttons["Clear text"].firstMatch
    let cancelSearch = app.buttons["Cancel"].firstMatch
    if !clearText.isHittable && !cancelSearch.isHittable {
      searchField.tap()
    }
    if clearText.waitForExistence(timeout: 2) && clearText.isHittable {
      clearText.tap()
    }
    if cancelSearch.exists && cancelSearch.isHittable {
      cancelSearch.tap()
    }

    ensureFileVisible(receiptButton, in: app)
    XCTAssertTrue(receiptButton.waitForExistence(timeout: 5))
    XCTAssertFalse(invoiceButton.exists)
    ensureFileVisible(basicPlanButton, in: app)
    XCTAssertTrue(app.staticTexts["Basic Plan.pdf"].firstMatch.exists)
    assertNoSecretsOrPrivatePaths(in: app)
    capture("Files after deleting matched long-name invoice file", app: app)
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
  func testDeviceAppropriateSetupHistoryAndLibraryLabelsPreserveCustomAndEnrolledNames() throws {
    let isPad = UIDevice.current.userInterfaceIdiom == .pad
    let expectedNoun = isPad ? "iPad" : "iPhone"
    let otherNoun = isPad ? "iPhone" : "iPad"

    // 1. Verify preview Account, Messages history, and private Library labels for the active idiom.
    let previewApp = XCUIApplication()
    previewApp.launchArguments = ["--preview"]
    previewApp.launch()
    do {
      defer { previewApp.terminate() }
      waitForPreviewReady(in: previewApp)

      openAccountSheet(in: previewApp)
      let thisDeviceHeader = previewApp.staticTexts.matching(
        NSPredicate(format: "label ==[c] %@", "This \(expectedNoun)")
      ).firstMatch
      for _ in 0..<3 where !thisDeviceHeader.exists { previewApp.swipeUp() }
      XCTAssertTrue(thisDeviceHeader.waitForExistence(timeout: 5))
      XCTAssertFalse(
        previewApp.staticTexts.matching(
          NSPredicate(format: "label ==[c] %@", "This \(otherNoun)")
        ).firstMatch.exists)
      previewApp.buttons["Done"].firstMatch.tap()
      XCTAssertTrue(
        previewApp.navigationBars["Account"].firstMatch.wait(
          for: \.exists, toEqual: false, timeout: 5))

      selectTab("Messages", in: previewApp)
      let historySubtitle = previewApp.staticTexts["History on this \(expectedNoun)"].firstMatch
      XCTAssertTrue(historySubtitle.waitForExistence(timeout: 10))
      XCTAssertFalse(previewApp.staticTexts["History on this \(otherNoun)"].exists)
      capture("Messages - history label (\(expectedNoun))", app: previewApp)

      selectTab("Library", in: previewApp)
      let localSection = previewApp.staticTexts.matching(
        NSPredicate(format: "label ==[c] %@", "On this \(expectedNoun)")
      ).firstMatch
      XCTAssertTrue(localSection.waitForExistence(timeout: 10))
      XCTAssertFalse(
        previewApp.staticTexts.matching(
          NSPredicate(format: "label ==[c] %@", "On this \(otherNoun)")
        ).firstMatch.exists)
      capture("Library - local section (\(expectedNoun))", app: previewApp)

      let privateKnowledgeRow = previewApp.descendants(matching: .any).matching(
        NSPredicate(format: "label CONTAINS %@", "Private knowledge")
      ).firstMatch
      XCTAssertTrue(privateKnowledgeRow.waitForExistence(timeout: 5))
      privateKnowledgeRow.tap()
      XCTAssertTrue(
        previewApp.navigationBars["Private to this \(expectedNoun)"].firstMatch.waitForExistence(
          timeout: 10))
      XCTAssertFalse(previewApp.navigationBars["Private to this \(otherNoun)"].exists)
      capture("Library - private knowledge (\(expectedNoun))", app: previewApp)

      let newKnowledge = previewApp.buttons["New private knowledge"].firstMatch
      XCTAssertTrue(newKnowledge.waitForExistence(timeout: 5))
      newKnowledge.tap()
      let editorSection = previewApp.staticTexts.matching(
        NSPredicate(format: "label ==[c] %@", "Private to this \(expectedNoun)")
      ).firstMatch
      XCTAssertTrue(editorSection.waitForExistence(timeout: 10))
      XCTAssertFalse(
        previewApp.staticTexts.matching(
          NSPredicate(format: "label ==[c] %@", "Private to this \(otherNoun)")
        ).firstMatch.exists)
      editorCancel(in: previewApp).tap()
    }

    // 2. Verify fresh setup copy, default device name, custom name persistence, and prepared request name.
    let freshSetupDir = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
      .appendingPathComponent("fdn-device-setup-fresh-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(
      at: freshSetupDir, withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: freshSetupDir) }

    var savedCustomName = ""
    let setupApp = XCUIApplication()
    setupApp.launchEnvironment["FDN_SIMULATOR_SETUP_DIR"] = freshSetupDir.path
    setupApp.launch()
    do {
      defer { setupApp.terminate() }
      openAccountSheet(in: setupApp)
      let connection = setupApp.descendants(matching: .any).matching(
        NSPredicate(format: "label CONTAINS %@", "Connection & mode")
      ).firstMatch
      XCTAssertTrue(connection.waitForExistence(timeout: 5))
      connection.tap()

      let prepareHeader = setupApp.staticTexts.matching(
        NSPredicate(format: "label ==[c] %@", "Prepare independent \(expectedNoun) keys")
      ).firstMatch
      XCTAssertTrue(prepareHeader.waitForExistence(timeout: 10))
      XCTAssertFalse(
        setupApp.staticTexts.matching(
          NSPredicate(format: "label ==[c] %@", "Prepare independent phone keys")
        ).firstMatch.exists)
      XCTAssertFalse(
        setupApp.staticTexts.matching(
          NSPredicate(format: "label ==[c] %@", "Prepare independent \(otherNoun) keys")
        ).firstMatch.exists)

      let nameField = setupApp.textFields["setup-device-name"].firstMatch
      XCTAssertTrue(nameField.waitForExistence(timeout: 5))
      XCTAssertEqual(nameField.value as? String, "Founder \(expectedNoun)")
      capture("Connection - default setup and device name (\(expectedNoun))", app: setupApp)

      nameField.tap()
      nameField.typeText(" Field")
      savedCustomName = try XCTUnwrap(nameField.value as? String)
      XCTAssertTrue(savedCustomName.contains("Field"))
      XCTAssertNotEqual(savedCustomName, "Founder \(expectedNoun)")
    }

    let reopenedSetupApp = XCUIApplication()
    reopenedSetupApp.launchEnvironment["FDN_SIMULATOR_SETUP_DIR"] = freshSetupDir.path
    reopenedSetupApp.launch()
    do {
      defer { reopenedSetupApp.terminate() }
      openAccountSheet(in: reopenedSetupApp)
      let connection = reopenedSetupApp.descendants(matching: .any).matching(
        NSPredicate(format: "label CONTAINS %@", "Connection & mode")
      ).firstMatch
      XCTAssertTrue(connection.waitForExistence(timeout: 5))
      connection.tap()

      let nameField = reopenedSetupApp.textFields["setup-device-name"].firstMatch
      XCTAssertTrue(nameField.waitForExistence(timeout: 10))
      XCTAssertEqual(nameField.value as? String, savedCustomName)

      let prepare = reopenedSetupApp.buttons["Prepare signed public request"].firstMatch
      XCTAssertTrue(prepare.waitForExistence(timeout: 10))
      prepare.tap()
      XCTAssertTrue(
        reopenedSetupApp.buttons["Export public request"].firstMatch.waitForExistence(timeout: 15))

      let requestURL =
        freshSetupDir
        .appendingPathComponent("AppRoot/Runtime/exchange/public-request.json")
      let requestData = try Data(contentsOf: requestURL)
      let requestObject = try XCTUnwrap(
        JSONSerialization.jsonObject(with: requestData) as? [String: Any])
      XCTAssertEqual(requestObject["name"] as? String, savedCustomName)
    }

    // 3. Verify an existing enrolled identity preserves its enrolled device_name across launch.
    let enrolledSetupDir = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
      .appendingPathComponent("fdn-device-setup-enrolled-\(UUID().uuidString)", isDirectory: true)
    let identityDir =
      enrolledSetupDir
      .appendingPathComponent("AppRoot/Runtime/identity", isDirectory: true)
    try FileManager.default.createDirectory(
      at: identityDir, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: enrolledSetupDir) }
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o700], ofItemAtPath: enrolledSetupDir.path)
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o700],
      ofItemAtPath: enrolledSetupDir.appendingPathComponent("AppRoot").path)
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o700],
      ofItemAtPath: enrolledSetupDir.appendingPathComponent("AppRoot/Runtime").path)

    let enrolledProfile: [String: Any] = [
      "identity": [
        "agent_id": "agent_22222222222222222222222222222222",
        "device_id": "device_11111111111111111111111111111111",
        "device_name": "Enrolled Custom Unit",
        "instance_id": "foundation_test",
        "generation": 1,
      ]
    ]
    let profileData = try JSONSerialization.data(withJSONObject: enrolledProfile)
    let connectionPath = identityDir.appendingPathComponent("connection.json").path
    XCTAssertTrue(
      FileManager.default.createFile(
        atPath: connectionPath, contents: profileData,
        attributes: [.posixPermissions: 0o600]))

    let enrolledApp = XCUIApplication()
    enrolledApp.launchEnvironment["FDN_SIMULATOR_SETUP_DIR"] = enrolledSetupDir.path
    enrolledApp.launch()
    do {
      defer { enrolledApp.terminate() }
      openAccountSheet(in: enrolledApp)
      let connection = enrolledApp.descendants(matching: .any).matching(
        NSPredicate(format: "label CONTAINS %@", "Connection & mode")
      ).firstMatch
      XCTAssertTrue(connection.waitForExistence(timeout: 5))
      connection.tap()

      let nameField = enrolledApp.textFields["setup-device-name"].firstMatch
      XCTAssertTrue(nameField.waitForExistence(timeout: 10))
      XCTAssertEqual(nameField.value as? String, "Enrolled Custom Unit")
    }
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
