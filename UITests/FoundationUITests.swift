import XCTest

final class FoundationUITests: XCTestCase {
  @MainActor
  func testPreviewFileLibraryAndPublicationEditorStayExplicit() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    XCTAssertTrue(app.staticTexts["Needs your attention"].waitForExistence(timeout: 15))
    selectTab("More", in: app)
    app.staticTexts["Files & secure transfers"].tap()
    XCTAssertTrue(
      app.staticTexts["Upload deliberately selected content"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Choose file and upload privately"].isEnabled)
    app.navigationBars.buttons.firstMatch.tap()
    app.staticTexts["Diaries, skills & ideas"].tap()
    XCTAssertTrue(app.buttons["New publication"].waitForExistence(timeout: 10))
    app.buttons["New publication"].tap()
    XCTAssertTrue(app.staticTexts["Explicit team publication"].waitForExistence(timeout: 10))
    let body = app.textViews.firstMatch
    XCTAssertTrue(body.exists)
    body.tap()
    body.typeText("Fictional unsent shared publication")
    app.buttons["Cancel"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 5))
    app.buttons["Discard changes"].tap()
    app.terminate()
  }

  @MainActor
  func testPreviewNavigationThreadingWorklogsAndDirtyCancellation() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    XCTAssertTrue(app.staticTexts["Needs your attention"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.staticTexts["preview-banner"].exists)
    selectTab("Tasks", in: app)
    let task = app.staticTexts["Polish the onboarding flow"]
    XCTAssertTrue(task.waitForExistence(timeout: 10))
    task.tap()
    let section = app.buttons["task-section"]
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    section.tap()
    app.buttons["Worklogs"].tap()
    XCTAssertTrue(app.buttons["Add worklog"].waitForExistence(timeout: 10))
    let worklogs = XCTAttachment(screenshot: app.screenshot())
    worklogs.name = "Separate worklogs"
    worklogs.lifetime = .keepAlways
    add(worklogs)
    section.tap()
    app.buttons["Comments"].tap()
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
    app.buttons["New"].firstMatch.tap()
    let body = app.textViews["editor-body"]
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    body.tap()
    body.typeText("Fictional unsent draft")
    app.buttons["Cancel"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 5))
    app.buttons["Keep editing"].tap()
    XCTAssertTrue(body.exists)
    app.buttons["Cancel"].firstMatch.tap()
    app.buttons["Discard changes"].tap()
    XCTAssertTrue(app.buttons["New"].firstMatch.waitForExistence(timeout: 5))
    app.terminate()
  }

  @MainActor
  func testActualEmbeddedPhonePreparationWithoutEnrollmentOrNetwork() throws {
    let app = XCUIApplication()
    app.launch()
    selectTab("More", in: app)
    app.staticTexts["Connection and identity"].tap()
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
    XCTAssertTrue(app.staticTexts["Needs your attention"].waitForExistence(timeout: 15))
    selectTab("Tasks", in: app)
    app.staticTexts["Polish the onboarding flow"].tap()
    let section = app.buttons["task-section"]
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    section.tap()
    app.buttons["Worklogs"].tap()
    XCTAssertTrue(app.buttons["Add worklog"].waitForExistence(timeout: 10))
    XCUIDevice.shared.orientation = .landscapeLeft
    XCTAssertTrue(section.waitForExistence(timeout: 10))
    XCTAssertTrue(section.label.contains("Worklogs"))
    let expanded = XCTAttachment(screenshot: app.screenshot())
    expanded.name = "Adaptive task detail after size change"
    expanded.lifetime = .keepAlways
    add(expanded)
    app.buttons["Add worklog"].tap()
    let body = app.textViews["editor-body"]
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    body.tap()
    body.typeText("Retain this fictional draft across resizing.")
    XCUIDevice.shared.orientation = .portrait
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    XCTAssertTrue((body.value as? String)?.contains("Retain this fictional draft") == true)
    XCTAssertTrue(app.buttons["Cancel"].firstMatch.isHittable)
    XCTAssertTrue(app.buttons["editor-publish"].isHittable)
    XCUIDevice.shared.press(.home)
    app.activate()
    XCTAssertTrue(body.waitForExistence(timeout: 15))
    XCTAssertTrue((body.value as? String)?.contains("Retain this fictional draft") == true)
    app.buttons["Cancel"].firstMatch.tap()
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
    XCTAssertTrue(app.staticTexts["Needs your attention"].waitForExistence(timeout: 15))
    selectTab("Tasks", in: app)
    app.staticTexts["Polish the onboarding flow"].tap()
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
    XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Cancel"].firstMatch.isHittable)
    XCTAssertTrue(app.buttons["editor-publish"].isHittable)
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "Accessible editor actions on the current viewport"
    screenshot.lifetime = .keepAlways
    add(screenshot)
    app.buttons["Cancel"].firstMatch.tap()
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
