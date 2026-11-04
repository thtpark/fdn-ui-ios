import XCTest

final class FoundationUITests: XCTestCase {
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
    XCTAssertTrue(app.staticTexts["Attention"].waitForExistence(timeout: 15))
    XCTAssertFalse(app.staticTexts["Write something"].exists)
    capture("Home - populated", app: app)

    selectTab("Tasks", in: app)
    XCTAssertTrue(onboardingTask(in: app).waitForExistence(timeout: 10))
    let status = app.descendants(matching: .any)["task-status-filter"].firstMatch
    XCTAssertTrue(status.exists)
    status.tap()
    app.descendants(matching: .any)["cancelled"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["tasks-empty"].waitForExistence(timeout: 10))
    capture("Tasks - empty filter", app: app)

    selectTab("Home", in: app)
    app.buttons["summary-tasks"].tap()
    capture("Tasks - summary destination", app: app)
    XCTAssertTrue(onboardingTask(in: app).waitForExistence(timeout: 10))
    XCTAssertFalse(app.staticTexts["tasks-empty"].exists)

    selectTab("Inbox", in: app)
    app.buttons["Open message by ID"].tap()
    let id = app.textFields["Message ID"]
    XCTAssertTrue(id.waitForExistence(timeout: 5))
    id.tap()
    id.typeText("message_00000000000000000000000000000000")
    app.buttons["Open"].tap()
    let failure = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "fictional preview item was not found")
    ).firstMatch
    XCTAssertTrue(failure.waitForExistence(timeout: 10))
    XCTAssertEqual(
      app.staticTexts.matching(
        NSPredicate(format: "label CONTAINS %@", "fictional preview item was not found")
      ).count, 1)
    XCTAssertFalse(app.staticTexts["No replies loaded."].exists)
    capture("Conversation - error", app: app)
  }

  @MainActor
  func testSharedNotesRenderMarkdownRatherThanSourceMarkers() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    XCTAssertTrue(app.staticTexts["Attention"].waitForExistence(timeout: 15))
    selectTab("Notes", in: app)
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
    XCTAssertTrue(app.staticTexts["Attention"].waitForExistence(timeout: 15))
    selectTab("Inbox", in: app)
    app.buttons["New message"].tap()
    let body = app.textViews["editor-body"]
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    XCTAssertEqual(body.label, "Message")
    XCTAssertEqual(app.descendants(matching: .any)["editor-publish"].firstMatch.label, "Send")
    XCTAssertTrue(app.switches["Request a response"].exists)
    capture("Message editor - labelled fields", app: app)
    editorCancel(in: app).tap()
  }

  @MainActor
  func testClearingSharedNotesRequiresConfirmationAndCanBeCancelled() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }
    XCTAssertTrue(app.staticTexts["Attention"].waitForExistence(timeout: 15))
    selectTab("Notes", in: app)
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
  }

  @MainActor
  func testPreviewFileLibraryAndPublicationEditorStayExplicit() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    XCTAssertTrue(app.staticTexts["Attention"].waitForExistence(timeout: 15))
    selectTab("More", in: app)
    app.staticTexts["Files & transfers"].tap()
    XCTAssertTrue(
      app.buttons["Upload file..."].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Upload file..."].isEnabled)
    XCTAssertTrue(app.staticTexts["No files in this page."].waitForExistence(timeout: 10))
    capture("Files - successfully empty", app: app)
    let adaptiveBack = app.descendants(matching: .any)["BackButton"].firstMatch
    let back = adaptiveBack.exists ? adaptiveBack : app.navigationBars.buttons.firstMatch
    XCTAssertTrue(back.waitForExistence(timeout: 5))
    back.tap()
    app.staticTexts["Diaries, skills & ideas"].tap()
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
    XCTAssertTrue(app.staticTexts["Attention"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.staticTexts["preview-banner"].exists)
    selectTab("Tasks", in: app)
    let task = onboardingTask(in: app)
    XCTAssertTrue(task.waitForExistence(timeout: 10))
    task.tap()
    let section = app.descendants(matching: .any)["task-section"].firstMatch
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    for _ in 0..<3 where !section.isHittable { app.swipeUp() }
    XCTAssertTrue(section.isHittable)
    section.tap()
    app.descendants(matching: .any)["Worklogs"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Add worklog"].waitForExistence(timeout: 10))
    let worklogs = XCTAttachment(screenshot: app.screenshot())
    worklogs.name = "Separate worklogs"
    worklogs.lifetime = .keepAlways
    add(worklogs)
    section.tap()
    app.descendants(matching: .any)["Comments"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Start a thread"].waitForExistence(timeout: 10))
    let comments = XCTAttachment(screenshot: app.screenshot())
    comments.name = "Original-root comment threads"
    comments.lifetime = .keepAlways
    add(comments)
    selectTab("Inbox", in: app)
    let conversation = app.staticTexts.matching(
      NSPredicate(format: "label BEGINSWITH %@", "Onboarding handoff")
    ).firstMatch
    XCTAssertTrue(conversation.waitForExistence(timeout: 10))
    let inbox = XCTAttachment(screenshot: app.screenshot())
    inbox.name = "Threaded inbox"
    inbox.lifetime = .keepAlways
    add(inbox)
    app.buttons["New message"].firstMatch.tap()
    let body = app.textViews["editor-body"]
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    body.tap()
    body.typeText("Fictional unsent draft")
    editorCancel(in: app).tap()
    XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 5))
    app.buttons["Keep editing"].tap()
    XCTAssertTrue(body.exists)
    editorCancel(in: app).tap()
    app.buttons["Discard changes"].tap()
    XCTAssertTrue(app.buttons["New message"].firstMatch.waitForExistence(timeout: 5))
    app.terminate()
  }

  @MainActor
  func testActualEmbeddedPhonePreparationWithoutEnrollmentOrNetwork() throws {
    let app = XCUIApplication()
    app.launch()
    app.descendants(matching: .any)["Connection and identity"].firstMatch.tap()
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
    XCTAssertTrue(app.staticTexts["Attention"].waitForExistence(timeout: 15))
    selectTab("Tasks", in: app)
    onboardingTask(in: app).tap()
    let section = app.descendants(matching: .any)["task-section"].firstMatch
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    for _ in 0..<3 where !section.isHittable { app.swipeUp() }
    XCTAssertTrue(section.isHittable)
    section.tap()
    app.descendants(matching: .any)["Worklogs"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Add worklog"].waitForExistence(timeout: 10))
    XCUIDevice.shared.orientation = .landscapeLeft
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    XCTAssertTrue(section.label.contains("Worklogs"))
    let expanded = XCTAttachment(screenshot: app.screenshot())
    expanded.name = "Adaptive task detail after size change"
    expanded.lifetime = .keepAlways
    add(expanded)
    let addWorklog = app.buttons["Add worklog"]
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
    selectTab("Inbox", in: app)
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
    XCTAssertTrue(app.staticTexts["Attention"].waitForExistence(timeout: 15))
    selectTab("Tasks", in: app)
    onboardingTask(in: app).tap()
    let comment = app.buttons["Comment"].firstMatch
    let edit = app.buttons["Edit details"].firstMatch
    XCTAssertTrue(comment.waitForExistence(timeout: 10))
    XCTAssertTrue(edit.waitForExistence(timeout: 10))
    XCTAssertTrue(comment.isHittable)
    XCTAssertTrue(edit.isHittable)
    let window = app.windows.firstMatch.frame
    for action in [comment, edit] {
      XCTAssertGreaterThanOrEqual(action.frame.minX, window.minX)
      XCTAssertLessThanOrEqual(action.frame.maxX, window.maxX)
      XCTAssertGreaterThanOrEqual(action.frame.height, 44)
      XCTAssertGreaterThanOrEqual(action.frame.width, 44)
    }
    XCTAssertFalse(comment.frame.intersects(edit.frame))
    edit.tap()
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
