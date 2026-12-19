import Foundation
import FoundationCore
import Testing

@testable import FoundationMobile

@Suite("Recurrence weekday selection")
@MainActor
struct RecurrenceWeekdaySelectionTests {
  @Test
  func weeklyCreateAndEditRoundTripFromTuesdayThursdayToSunday() async throws {
    #expect(
      RecurrenceWeekday.all.map(\.id) == [1, 2, 3, 4, 5, 6, 7])
    #expect(
      RecurrenceWeekday.all.map(\.shortLabel) == ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"])
    #expect(
      RecurrenceWeekday.all.map(\.fullName) == [
        "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday",
      ])

    let root = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let session = MobileSession(preview: true, root: root)
    await session.activate()
    let actorID = session.model.actor?.id ?? PreviewIDs.mira

    let createRequest = EditorRequest(.taskCreate)
    var createDraft = EditorDraft(request: createRequest, actorID: actorID)
    createDraft.title = "Weekly iOS weekday round-trip"
    createDraft.project = PreviewIDs.project
    createDraft.description = "Verify Tuesday and Thursday selection during task creation."
    createDraft.criteria = "Submits [2, 4] and reopens with both selected."
    createDraft.repetitive = true
    createDraft.configureRecurrence = true
    createDraft.recurrenceCadence = "weekly"
    createDraft.recurrenceTimezone = "UTC"

    #expect(createDraft.normalizedRecurrenceWeekdays == [1])
    #expect(createDraft.isRecurrenceWeekdaySelected(1))
    #expect(createDraft.recurrenceWeekdaySummary == "Mon")

    // Unselect default Monday, then select Thursday and Tuesday (verifying ascending normalization).
    createDraft.toggleRecurrenceWeekday(1)
    #expect(createDraft.normalizedRecurrenceWeekdays.isEmpty)
    #expect(
      createDraft.recurrenceWeekdayValidationMessage(for: .taskCreate)
        == "Select at least one weekday.")

    createDraft.toggleRecurrenceWeekday(4)
    createDraft.toggleRecurrenceWeekday(2)
    #expect(createDraft.normalizedRecurrenceWeekdays == [2, 4])
    #expect(createDraft.recurrenceWeekdaySummary == "Tue, Thu")
    #expect(createDraft.recurrenceWeekdayValidationMessage(for: .taskCreate) == nil)

    let createdProposal = try await session.model.perform(
      createDraft.mutation(for: createRequest), notifyOnSuccess: false)
    let createdTask = try #require(createdProposal.result)
    let taskID = try createdTask.requiredString("id")
    #expect(createdTask["recurrence"]?["cadence"]?.string == "weekly")
    #expect(createdTask["recurrence"]?["weekdays"] == .array([.integer(2), .integer(4)]))

    await session.model.load(ReadQuery(.task, id: taskID))
    await session.model.load(ReadQuery(.taskRecurrence, id: taskID))
    let loadedTask = try #require(session.model.resource(ReadQuery(.task, id: taskID)).value)
    let loadedStatus = try #require(
      session.model.resource(ReadQuery(.taskRecurrence, id: taskID)).value)
    #expect(loadedTask["recurrence"]?["weekdays"] == .array([.integer(2), .integer(4)]))
    #expect(loadedStatus["rule"]?["weekdays"] == .array([.integer(2), .integer(4)]))

    // Reopen weekly recurrence editor: both Tuesday and Thursday must be selected.
    let editRequest = EditorRequest(.taskRecurrence, target: taskID, basis: loadedTask)
    var editDraft = EditorDraft(request: editRequest, actorID: actorID)
    #expect(editDraft.recurrenceCadence == "weekly")
    #expect(editDraft.normalizedRecurrenceWeekdays == [2, 4])
    #expect(editDraft.isRecurrenceWeekdaySelected(2))
    #expect(editDraft.isRecurrenceWeekdaySelected(4))
    for day in [1, 3, 5, 6, 7] {
      #expect(!editDraft.isRecurrenceWeekdaySelected(day))
    }
    #expect(editDraft.recurrenceWeekdaySummary == "Tue, Thu")
    #expect(editDraft.recurrenceWeekdayValidationMessage(for: .taskRecurrence) == nil)

    // Change from Tuesday & Thursday [2, 4] to Sunday [7].
    editDraft.toggleRecurrenceWeekday(2)
    editDraft.toggleRecurrenceWeekday(4)
    #expect(editDraft.normalizedRecurrenceWeekdays.isEmpty)
    #expect(
      editDraft.recurrenceWeekdayValidationMessage(for: .taskRecurrence)
        == "Select at least one weekday.")

    editDraft.toggleRecurrenceWeekday(7)
    editDraft.reason = "Move weekly schedule from Tuesday/Thursday to Sunday"
    #expect(editDraft.normalizedRecurrenceWeekdays == [7])
    #expect(editDraft.recurrenceWeekdaySummary == "Sun")
    #expect(editDraft.recurrenceWeekdayValidationMessage(for: .taskRecurrence) == nil)

    let updatedProposal = try await session.model.perform(
      editDraft.mutation(for: editRequest), notifyOnSuccess: false)
    let updatedTask = try #require(updatedProposal.result)
    #expect(updatedTask["recurrence"]?["weekdays"] == .array([.integer(7)]))

    let reopenedDraft = EditorDraft(
      request: EditorRequest(.taskRecurrence, target: taskID, basis: updatedTask),
      actorID: actorID)
    #expect(reopenedDraft.normalizedRecurrenceWeekdays == [7])
    #expect(reopenedDraft.isRecurrenceWeekdaySelected(7))
    #expect(!reopenedDraft.isRecurrenceWeekdaySelected(2))
    #expect(!reopenedDraft.isRecurrenceWeekdaySelected(4))

    await session.close()
  }

  @Test
  func emptyWeeklySelectionBlocksCreateAndEditWithClearMessage() {
    let createRequest = EditorRequest(.taskCreate)
    var createDraft = EditorDraft(request: createRequest, actorID: PreviewIDs.mira)
    createDraft.title = "Empty weekly validation"
    createDraft.project = PreviewIDs.project
    createDraft.description = "Spec"
    createDraft.criteria = "Criteria"
    createDraft.recurrenceTimezone = "UTC"
    createDraft.recurrenceWeekdays = []

    // Non-repetitive or unconfigured schedule tasks are not blocked by empty weekdays.
    #expect(!createDraft.requiresWeeklyWeekdaySelection(for: .taskCreate))
    #expect(createDraft.recurrenceWeekdayValidationMessage(for: .taskCreate) == nil)

    createDraft.repetitive = true
    #expect(!createDraft.requiresWeeklyWeekdaySelection(for: .taskCreate))
    #expect(createDraft.recurrenceWeekdayValidationMessage(for: .taskCreate) == nil)

    createDraft.configureRecurrence = true
    createDraft.recurrenceCadence = "weekly"
    #expect(createDraft.requiresWeeklyWeekdaySelection(for: .taskCreate))
    #expect(createDraft.recurrenceWeekdaySummary == "None selected")
    #expect(
      createDraft.recurrenceWeekdayValidationMessage(for: .taskCreate)
        == "Select at least one weekday.")
    do {
      _ = try createDraft.mutation(for: createRequest)
      Issue.record("Weekly create with empty weekdays must throw CLIFailure.invalid.")
    } catch let failure as CLIFailure {
      #expect(failure.code == "invalid")
      #expect(failure.message.contains("Select at least one weekday"))
    } catch {
      Issue.record("Unexpected error: \(error)")
    }

    // Malformed / out-of-range basis weekdays on edit also normalize to empty and block save.
    let malformedTask: JSONValue = .object([
      "id": .string(PreviewIDs.task),
      "revision": .integer(3),
      "repetitive": .bool(true),
      "recurrence": .object([
        "cadence": .string("weekly"),
        "interval": .integer(1),
        "timezone": .string("UTC"),
        "hour": .integer(9),
        "minute": .integer(0),
        "weekdays": .array([.integer(0), .integer(9)]),
      ]),
    ])
    let editRequest = EditorRequest(.taskRecurrence, target: PreviewIDs.task, basis: malformedTask)
    var editDraft = EditorDraft(request: editRequest, actorID: PreviewIDs.mira)
    editDraft.reason = "Attempt save without valid weekdays"
    #expect(editDraft.normalizedRecurrenceWeekdays.isEmpty)
    #expect(
      editDraft.recurrenceWeekdayValidationMessage(for: .taskRecurrence)
        == "Select at least one weekday.")
    do {
      _ = try editDraft.mutation(for: editRequest)
      Issue.record("Weekly edit with empty weekdays must throw CLIFailure.invalid.")
    } catch let failure as CLIFailure {
      #expect(failure.code == "invalid")
      #expect(failure.message.contains("Select at least one weekday"))
    } catch {
      Issue.record("Unexpected error: \(error)")
    }
  }

  @Test(arguments: ["hourly", "daily", "monthly"])
  func nonWeeklyCadencesOmitWeekdaysInCreateAndEdit(cadence: String) async throws {
    let root = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let session = MobileSession(preview: true, root: root)
    await session.activate()
    let actorID = session.model.actor?.id ?? PreviewIDs.mira

    let createRequest = EditorRequest(.taskCreate)
    var createDraft = EditorDraft(request: createRequest, actorID: actorID)
    createDraft.title = "Nonweekly \(cadence) task"
    createDraft.project = PreviewIDs.project
    createDraft.description = "Verify \(cadence) omits weekdays."
    createDraft.criteria = "No weekdays key in recurrence payload."
    createDraft.repetitive = true
    createDraft.configureRecurrence = true
    createDraft.recurrenceCadence = cadence
    createDraft.recurrenceTimezone = "UTC"
    createDraft.recurrenceMonthDay = 15
    createDraft.recurrenceWeekdays = [2, 4]

    #expect(!createDraft.requiresWeeklyWeekdaySelection(for: .taskCreate))
    #expect(createDraft.recurrenceWeekdayValidationMessage(for: .taskCreate) == nil)

    let createdProposal = try await session.model.perform(
      createDraft.mutation(for: createRequest), notifyOnSuccess: false)
    let createdTask = try #require(createdProposal.result)
    let taskID = try createdTask.requiredString("id")
    #expect(createdTask["recurrence"]?["cadence"]?.string == cadence)
    #expect(createdTask["recurrence"]?["weekdays"] == nil)
    if cadence == "monthly" {
      #expect(createdTask["recurrence"]?["month_day"]?.integer == 15)
    } else {
      #expect(createdTask["recurrence"]?["month_day"] == nil)
    }

    // Even if recurrenceWeekdays is empty on edit, non-weekly cadences remain valid and omit weekdays.
    let editRequest = EditorRequest(.taskRecurrence, target: taskID, basis: createdTask)
    var editDraft = EditorDraft(request: editRequest, actorID: actorID)
    editDraft.recurrenceCadence = cadence
    editDraft.recurrenceTimezone = "UTC"
    editDraft.recurrenceWeekdays = []
    editDraft.recurrenceInterval = 2
    editDraft.reason = "Update \(cadence) interval"
    #expect(!editDraft.requiresWeeklyWeekdaySelection(for: .taskRecurrence))
    #expect(editDraft.recurrenceWeekdayValidationMessage(for: .taskRecurrence) == nil)

    let updatedProposal = try await session.model.perform(
      editDraft.mutation(for: editRequest), notifyOnSuccess: false)
    let updatedTask = try #require(updatedProposal.result)
    #expect(updatedTask["recurrence"]?["cadence"]?.string == cadence)
    #expect(updatedTask["recurrence"]?["interval"]?.integer == 2)
    #expect(updatedTask["recurrence"]?["weekdays"] == nil)

    await session.close()
  }

  private func fixtureDirectory() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(
      "FoundationWeekdaySelectionTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(
      at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    return root
  }
}
