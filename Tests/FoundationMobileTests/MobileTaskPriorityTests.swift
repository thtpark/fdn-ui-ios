import Foundation
import FoundationCore
import Testing

@testable import FoundationMobile

@Suite("Mobile task priority")
@MainActor
struct MobileTaskPriorityTests {
  @Test
  func pickerPreservesWireWeightsAndDefault() throws {
    let request = EditorRequest(.taskCreate)
    var fields = EditorDraft(request: request, actorID: PreviewIDs.mira)
    fields.project = PreviewIDs.project
    fields.title = "Example"
    #expect(TaskPriorityLevel(rawValue: fields.priority) == .p3)
    #expect(TaskPriorityLevel.allCases.map(\.label) == ["P1", "P2", "P3", "P4"])
    for (level, weight) in zip(TaskPriorityLevel.allCases, [4, 3, 2, 1]) {
      fields.priority = level.rawValue
      let body = try fields.mutation(for: request).body
      #expect(body["priority"]?.integer == Int64(weight))
      #expect(body["importance"]?.integer == 2)
    }
  }

  @Test
  func legacyAndCurrentSavedDraftsKeepTheirSchedulingWeight() throws {
    let basis: JSONValue = .object([
      "id": .string(PreviewIDs.task), "title": .string("Existing issue"),
      "project_id": .string(PreviewIDs.project), "revision": .integer(7),
      "priority": .integer(4), "importance": .integer(1),
    ])
    let request = EditorRequest(.taskEdit, target: PreviewIDs.task, basis: basis)
    var fields = EditorDraft(request: request, actorID: PreviewIDs.mira)
    fields.reason = "Update title"
    fields.title = "Revised title"
    let legacy = try JSONEncoder().encode(fields)
    let envelope = try JSONEncoder().encode(SavedPhoneEditorDraft(request: request, fields: fields))
    for bytes in [legacy, envelope] {
      let record = try JSONDecoder().decode(JSONValue.self, from: bytes)
      var restored = try PhoneEditorState.decodeSavedDraft(record, matching: request).fields
      #expect(TaskPriorityLevel(rawValue: restored.priority) == .p1)
      let edit = try restored.mutation(for: request)
      #expect(edit.body["priority"] == nil)
      #expect(edit.body["importance"] == nil)
      #expect(edit.revision == 7)
      restored.priority = TaskPriorityLevel.p4.rawValue
      let changed = try restored.mutation(for: request)
      #expect(changed.body["priority"]?.integer == 1)
      #expect(changed.body["importance"] == nil)
    }
  }

  @Test
  func focusBoardAndListKeepOlderUrgentTasksFirst() {
    let tasks: [JSONValue] = [1, 4, 2, 3].map { weight in
      .object(["priority": .integer(weight), "updated_at": .integer(10 - weight)])
    }
    let filtered = TaskFilters().matching(tasks)
    #expect(TaskPriorityLevel.sorted(tasks) == filtered)
    #expect(filtered.compactMap { TaskPriorityLevel(task: $0)?.label } == ["P1", "P2", "P3", "P4"])
    let demo = AppStoreDemoData.sampleTasks(now: 50_000, archAttachment: .null)
    #expect(demo.contains { TaskPriorityLevel(task: $0) == .p1 })
    #expect(demo.allSatisfy { (1...3).contains($0["importance"]?.integer ?? 0) })
  }
}
