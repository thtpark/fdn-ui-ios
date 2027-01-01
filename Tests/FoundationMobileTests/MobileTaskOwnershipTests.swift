import Foundation
import FoundationCore
import Testing

@testable import FoundationMobile

@Suite("Mobile completion ownership")
@MainActor
struct MobileTaskOwnershipTests {
  @Test
  func finishItDraftRestoresOwnerWithoutChangingRankOrVerification() throws {
    let request = EditorRequest(.taskCreate)
    var draft = EditorDraft(request: request, actorID: PreviewIDs.mira)
    draft.title = "Collect evidence"
    draft.project = PreviewIDs.project
    draft.priority = TaskPriorityLevel.p2.rawValue
    draft.assignee = PreviewIDs.atlas
    draft.completionMode = .finishIt
    let saved = SavedPhoneEditorDraft(request: request, fields: draft)
    let record = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(saved))
    let fields = try PhoneEditorState.decodeSavedDraft(record, matching: request).fields
    #expect(fields.completionMode == .finishIt)
    let body = try fields.mutation(for: request).body
    #expect(body["completion_mode"]?.string == "finish-it")
    #expect(body["coordination"]?["owner_id"]?.string == PreviewIDs.atlas)
    #expect(body["priority"] == .integer(3))
    #expect(body["skip_verification"] == nil)
  }

  @Test
  func supportRetainsParentIdentityAcrossRevisions() throws {
    let parent: JSONValue = .object([
      "id": .string(PreviewIDs.task), "revision": .integer(7),
      "status": .string("todo"), "assignee_id": .string(PreviewIDs.atlas),
      "completion_mode": .string("finish-it"),
      "coordination": .object(["owner_id": .string(PreviewIDs.atlas)]),
    ])
    let assistance = try TaskOwnership(parent).request(
      capability: "Measurements", outcome: "Measure changes", acceptance: "Document readings")
    #expect(assistance.target == PreviewIDs.task)
    #expect(assistance.revision == 7)
    #expect(assistance.body["kind"]?.string == "request-support")
    #expect(assistance.body["agent_id"] == nil)
    #expect(assistance.body["priority"] == nil)
    #expect(assistance.exactReplaySupported)
  }

  @Test
  func supportEditOverridesOnlyRankAndCanRestoreInheritance() throws {
    let basis: JSONValue = .object([
      "id": .string(PreviewIDs.task), "revision": .integer(12),
      "status": .string("todo"), "priority": .integer(2), "title": .string("Measure"),
      "support_for": .object([
        "task_id": .string(PreviewIDs.projectBrief), "capability": .string("Measurement"),
        "priority_override": .bool(true),
      ]),
    ])
    let request = EditorRequest(.taskEdit, target: PreviewIDs.task, basis: basis)
    var draft = EditorDraft(request: request, actorID: PreviewIDs.mira)
    draft.reason = "Coordinate timing"
    draft.priority = TaskPriorityLevel.p1.rawValue
    let mutation = try draft.mutation(for: request)
    #expect(mutation.body["priority"] == .integer(4))
    #expect(mutation.body["description"] == nil)
    #expect(mutation.body["title"] == nil)
    let reset = try TaskOwnership(basis).inheritPriority()
    #expect(reset.body["kind"] == .string("inherit-priority"))
    #expect(reset.revision == 12)
    #expect(!TaskOwnership(basis).canChangeMode)
  }
}
