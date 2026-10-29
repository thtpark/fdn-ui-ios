import XCTest

final class FoundationUITests: XCTestCase {
  @MainActor
  func testPreviewNavigationThreadingWorklogsAndDirtyCancellation() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    XCTAssertTrue(app.staticTexts["Needs your attention"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.staticTexts["preview-banner"].exists)
    app.tabBars.buttons["Tasks"].tap()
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
    app.tabBars.buttons["Inbox"].tap()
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
    XCTAssertTrue(app.tabBars.buttons["More"].waitForExistence(timeout: 10))
    app.tabBars.buttons["More"].tap()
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
}
