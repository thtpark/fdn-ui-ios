import XCTest

final class PhoneEditorWeekdayUITests: XCTestCase {
  override func setUp() async throws {
    try await super.setUp()
    continueAfterFailure = false
    await MainActor.run { XCUIDevice.shared.orientation = .portrait }
  }

  @MainActor
  func testWeeklyWeekdayCreateEditValidationAndNonWeeklyOmission() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--preview"]
    app.launch()
    defer { app.terminate() }

    XCTAssertTrue(app.navigationBars["Tasks"].firstMatch.waitForExistence(timeout: 15))

    let createButton = app.buttons["task-create"].firstMatch
    XCTAssertTrue(createButton.waitForExistence(timeout: 10))
    XCTAssertTrue(createButton.isEnabled)
    createButton.tap()

    XCTAssertTrue(app.navigationBars["Create task"].firstMatch.waitForExistence(timeout: 10))

    let titleField = app.textFields["editor-task-title"].firstMatch
    XCTAssertTrue(titleField.waitForExistence(timeout: 5))
    titleField.tap()
    let taskTitle = "Weekly Simulator Weekday Check"
    titleField.typeText(taskTitle + "\n")

    let projectPicker = app.descendants(matching: .any)["editor-task-project"].firstMatch
    scrollToHittable(projectPicker, in: app)
    projectPicker.tap()
    let fieldworkChoice = app.buttons["Fieldwork"].firstMatch
    XCTAssertTrue(fieldworkChoice.waitForExistence(timeout: 5))
    fieldworkChoice.tap()

    let repetitiveToggle = app.switches["editor-repetitive-toggle"].firstMatch
    scrollToHittable(repetitiveToggle, in: app)
    setSwitch(repetitiveToggle, to: true)

    let configureToggle = app.switches["editor-configure-recurrence-toggle"].firstMatch
    XCTAssertTrue(configureToggle.waitForExistence(timeout: 5))
    scrollToHittable(configureToggle, in: app)
    setSwitch(configureToggle, to: true)

    let monday = weekdayButton(1, in: app)
    let tuesday = weekdayButton(2, in: app)
    let wednesday = weekdayButton(3, in: app)
    let thursday = weekdayButton(4, in: app)
    let friday = weekdayButton(5, in: app)
    let saturday = weekdayButton(6, in: app)
    let sunday = weekdayButton(7, in: app)
    scrollToHittable(sunday, in: app)

    // Verify accessible labels, 44pt minimum touch targets, and default Monday [1] state.
    let expectedLabels = [
      (monday, "Monday"), (tuesday, "Tuesday"), (wednesday, "Wednesday"),
      (thursday, "Thursday"), (friday, "Friday"), (saturday, "Saturday"), (sunday, "Sunday"),
    ]
    for (button, expectedLabel) in expectedLabels {
      XCTAssertTrue(button.exists)
      XCTAssertEqual(button.label, expectedLabel)
      XCTAssertGreaterThanOrEqual(button.frame.width, 44)
      XCTAssertGreaterThanOrEqual(button.frame.height, 44)
    }
    XCTAssertTrue(monday.isSelected)
    for button in [tuesday, wednesday, thursday, friday, saturday, sunday] {
      XCTAssertFalse(button.isSelected)
    }

    // Unselect Monday: empty weekly selection must show a clear error and block submission.
    monday.tap()
    XCTAssertFalse(monday.isSelected)
    let weekdayError = app.descendants(matching: .any)["editor-weekdays-error"].firstMatch
    scrollToHittable(weekdayError, in: app)
    XCTAssertTrue(weekdayError.waitForExistence(timeout: 5))
    XCTAssertTrue(
      app.staticTexts["Select at least one weekday."].firstMatch.exists,
      "Expected clear inline empty-weekday validation message.")
    let summaryLabel = app.staticTexts["editor-weekdays-summary"].firstMatch
    XCTAssertEqual(summaryLabel.label, "None selected")
    let publishButton = app.buttons["editor-publish"].firstMatch
    XCTAssertFalse(publishButton.isEnabled)
    attachScreenshot("01-create-empty-weekly-blocked", app: app)

    // Select Tuesday and Thursday -> [2, 4].
    scrollToHittable(tuesday, in: app)
    tuesday.tap()
    thursday.tap()
    XCTAssertTrue(tuesday.isSelected)
    XCTAssertTrue(thursday.isSelected)
    for button in [monday, wednesday, friday, saturday, sunday] {
      XCTAssertFalse(button.isSelected)
    }
    XCTAssertFalse(app.staticTexts["Select at least one weekday."].firstMatch.exists)
    XCTAssertEqual(summaryLabel.label, "Tue, Thu")
    XCTAssertTrue(publishButton.isEnabled)
    attachScreenshot("02-create-tue-thu-selected", app: app)

    publishButton.tap()
    XCTAssertTrue(
      app.navigationBars["Create task"].firstMatch.wait(for: \.exists, toEqual: false, timeout: 10))

    // Locate the newly created draft task via List -> All assignees.
    let listSegment = app.segmentedControls["task-view-mode"].buttons["List"].firstMatch
    XCTAssertTrue(listSegment.waitForExistence(timeout: 5))
    listSegment.tap()

    let assigneeFilter = app.descendants(matching: .any)["task-assignee-filter"].firstMatch
    XCTAssertTrue(assigneeFilter.waitForExistence(timeout: 5))
    assigneeFilter.tap()
    let allAssignees = app.buttons["All assignees"].firstMatch
    XCTAssertTrue(allAssignees.waitForExistence(timeout: 5))
    allAssignees.tap()

    let createdRow = app.staticTexts[taskTitle].firstMatch
    XCTAssertTrue(createdRow.waitForExistence(timeout: 10))
    createdRow.tap()

    XCTAssertTrue(app.navigationBars["Task"].firstMatch.waitForExistence(timeout: 10))

    // Verify submitted [2, 4] in raw task JSON via Technical section.
    openTechnicalRawJSON(in: app)
    let initialRawJSON = rawTaskJSONText(in: app)
    XCTAssertTrue(
      compactJSON(initialRawJSON).contains("\"weekdays\":[2,4]"),
      "Expected submitted weekly recurrence weekdays [2,4] in raw JSON, got: \(initialRawJSON)")

    // Reopen Configure schedule: both Tuesday and Thursday must be selected.
    openConfigureSchedule(in: app)
    XCTAssertTrue(
      app.navigationBars["Configure recurrence schedule"].firstMatch.waitForExistence(timeout: 10))

    let editTuesday = weekdayButton(2, in: app)
    let editThursday = weekdayButton(4, in: app)
    let editSunday = weekdayButton(7, in: app)
    scrollToHittable(editSunday, in: app)
    XCTAssertTrue(editTuesday.isSelected)
    XCTAssertTrue(editThursday.isSelected)
    for day in [1, 3, 5, 6, 7] {
      XCTAssertFalse(weekdayButton(day, in: app).isSelected)
    }
    XCTAssertEqual(app.staticTexts["editor-weekdays-summary"].firstMatch.label, "Tue, Thu")
    attachScreenshot("03-reopen-tue-thu-selected", app: app)

    // Clear Tuesday & Thursday on edit -> verify empty weekly selection is blocked, then pick Sunday [7].
    editTuesday.tap()
    editThursday.tap()
    XCTAssertTrue(
      app.staticTexts["Select at least one weekday."].firstMatch.waitForExistence(timeout: 5))
    let saveButton = app.buttons["editor-publish"].firstMatch
    XCTAssertFalse(saveButton.isEnabled)

    editSunday.tap()
    XCTAssertTrue(editSunday.isSelected)
    XCTAssertFalse(editTuesday.isSelected)
    XCTAssertFalse(editThursday.isSelected)
    XCTAssertFalse(app.staticTexts["Select at least one weekday."].firstMatch.exists)
    XCTAssertEqual(app.staticTexts["editor-weekdays-summary"].firstMatch.label, "Sun")

    let reasonEditor = app.textViews["editor-change-reason"].firstMatch
    scrollToHittable(reasonEditor, in: app)
    reasonEditor.tap()
    reasonEditor.typeText("Move weekly schedule to Sunday")
    attachScreenshot("04-edit-sunday-selected", app: app)

    XCTAssertTrue(saveButton.isEnabled)
    saveButton.tap()
    XCTAssertTrue(
      app.navigationBars["Configure recurrence schedule"].firstMatch.wait(
        for: \.exists, toEqual: false, timeout: 10))

    let sundayRawJSON = rawTaskJSONText(in: app)
    XCTAssertTrue(
      compactJSON(sundayRawJSON).contains("\"weekdays\":[7]"),
      "Expected updated weekly recurrence weekdays [7] in raw JSON, got: \(sundayRawJSON)")

    // Reopen Configure schedule to confirm Sunday [7] persisted, then switch to Daily (nonweekly omits weekdays).
    openConfigureSchedule(in: app)
    XCTAssertTrue(
      app.navigationBars["Configure recurrence schedule"].firstMatch.waitForExistence(timeout: 10))
    XCTAssertTrue(weekdayButton(7, in: app).isSelected)
    for day in 1...6 {
      XCTAssertFalse(weekdayButton(day, in: app).isSelected)
    }

    let cadencePicker = app.descendants(matching: .any)["editor-recurrence-cadence"].firstMatch
    scrollToHittable(cadencePicker, in: app)
    cadencePicker.tap()
    let dailyChoice = app.buttons["Daily"].firstMatch
    XCTAssertTrue(dailyChoice.waitForExistence(timeout: 5))
    dailyChoice.tap()

    XCTAssertFalse(weekdayButton(7, in: app).exists)
    XCTAssertFalse(app.staticTexts["Select at least one weekday."].firstMatch.exists)
    attachScreenshot("05-nonweekly-daily-omits-weekdays", app: app)

    let dailyReason = app.textViews["editor-change-reason"].firstMatch
    scrollToHittable(dailyReason, in: app)
    dailyReason.tap()
    dailyReason.typeText("Switch cadence to daily without weekdays")
    app.buttons["editor-publish"].firstMatch.tap()
    XCTAssertTrue(
      app.navigationBars["Configure recurrence schedule"].firstMatch.wait(
        for: \.exists, toEqual: false, timeout: 10))

    let dailyRawJSON = rawTaskJSONText(in: app)
    let compactDaily = compactJSON(dailyRawJSON)
    XCTAssertTrue(
      compactDaily.contains("\"cadence\":\"daily\""),
      "Expected daily cadence in raw JSON, got: \(dailyRawJSON)")
    XCTAssertFalse(
      compactDaily.contains("\"weekdays\""),
      "Expected nonweekly daily cadence to omit weekdays key, got: \(dailyRawJSON)")
  }

  @MainActor
  private func weekdayButton(_ day: Int, in app: XCUIApplication) -> XCUIElement {
    app.buttons["editor-weekday-\(day)"].firstMatch
  }

  @MainActor
  private func setSwitch(_ element: XCUIElement, to enabled: Bool) {
    let target = enabled ? "1" : "0"
    if (element.value as? String) == target { return }
    element.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
    if (element.value as? String) != target {
      element.tap()
    }
    XCTAssertEqual(element.value as? String, target)
  }

  @MainActor
  private func scrollToHittable(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 8)
  {
    for _ in 0..<maxSwipes where !element.exists || !element.isHittable {
      app.swipeUp()
    }
    for _ in 0..<4 where !element.exists || !element.isHittable {
      app.swipeDown()
    }
    XCTAssertTrue(element.waitForExistence(timeout: 5))
  }

  @MainActor
  private func openConfigureSchedule(in app: XCUIApplication) {
    let button = app.buttons["Configure schedule"].firstMatch
    for _ in 0..<6 where !button.exists || !button.isHittable {
      app.swipeDown()
    }
    for _ in 0..<6 where !button.exists || !button.isHittable {
      app.swipeUp()
    }
    if button.exists && button.isHittable {
      button.tap()
      return
    }
    let options = app.buttons["task-actions"].firstMatch
    XCTAssertTrue(options.waitForExistence(timeout: 5))
    options.tap()
    let menuChoice = app.buttons["Configure recurrence…"].firstMatch
    XCTAssertTrue(menuChoice.waitForExistence(timeout: 5))
    menuChoice.tap()
  }

  @MainActor
  private func openTechnicalRawJSON(in app: XCUIApplication) {
    let rawDisclosure = app.buttons["Raw JSON"].firstMatch
    if rawDisclosure.exists && rawDisclosure.isHittable {
      return
    }
    let technicalDisclosure = app.buttons["Technical details"].firstMatch
    for _ in 0..<8 where !technicalDisclosure.exists || !technicalDisclosure.isHittable {
      app.swipeUp()
    }
    if technicalDisclosure.exists && technicalDisclosure.isHittable {
      technicalDisclosure.tap()
    }
    for _ in 0..<4 where !rawDisclosure.exists || !rawDisclosure.isHittable {
      app.swipeUp()
    }
    XCTAssertTrue(rawDisclosure.waitForExistence(timeout: 5))
    rawDisclosure.tap()
  }

  @MainActor
  private func rawTaskJSONText(in app: XCUIApplication) -> String {
    let predicate = NSPredicate(format: "label CONTAINS %@", "\"recurrence\"")
    let match = app.staticTexts.matching(predicate).firstMatch
    for _ in 0..<8 where !match.exists {
      app.swipeUp()
    }
    XCTAssertTrue(match.waitForExistence(timeout: 5))
    return match.label
  }

  private func compactJSON(_ value: String) -> String {
    value.components(separatedBy: .whitespacesAndNewlines).joined()
  }

  @MainActor
  private func attachScreenshot(_ name: String, app: XCUIApplication) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
