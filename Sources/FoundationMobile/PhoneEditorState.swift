import Foundation
import FoundationCore
import Observation

public struct SavedPhoneEditorDraft: Codable, Sendable {
  public var request: EditorRequest
  public var fields: EditorDraft

  public init(request: EditorRequest, fields: EditorDraft) {
    self.request = request
    self.fields = fields
  }
}

struct DecodedPhoneDraft: Sendable {
  let fields: EditorDraft
  let savedBasis: JSONValue?
  let hasExplicitEnvelope: Bool
}

@MainActor @Observable
public final class PhoneEditorState {
  public let session: MobileSession
  public let initialRequest: EditorRequest
  public let draftKey: String
  public private(set) var activeRequest: EditorRequest
  public var draft: EditorDraft
  public let original: EditorDraft
  public private(set) var binding: IdentityBinding?
  public private(set) var loaded = false
  public private(set) var restored = false
  public private(set) var saving = false
  public var failure: String?
  public private(set) var noteScopeBasis: JSONValue?
  public private(set) var currentNote: JSONValue?
  public private(set) var needsNoteReconciliation = false
  @ObservationIgnored private var autosave: Task<Void, Never>?

  public var model: AppModel { session.model }

  public var dirty: Bool { draft != original || restored || needsNoteReconciliation }

  public var hasUnresolvedDraft: Bool {
    model.unresolved.contains { $0.draftKey == draftKey }
  }

  public var savedNoteBasisRevision: Int64? {
    activeRequest.basis?["revision"]?.integer
  }

  public var savedNoteBasisContent: String? {
    activeRequest.basis?["content"]?.string
  }

  public var currentNoteRevision: Int64? {
    currentNote?["revision"]?.integer
  }

  public var currentNoteContent: String? {
    currentNote?["content"]?.string
  }

  public var hasUnknownNoteBasis: Bool {
    initialRequest.kind == .note && needsNoteReconciliation && savedNoteBasisRevision == nil
  }

  public init(session: MobileSession, request: EditorRequest) {
    self.session = session
    self.initialRequest = request
    self.draftKey = request.draftKey
    self.activeRequest = request
    let initialDraft = EditorDraft(request: request, actorID: session.model.actor?.id ?? "")
    self.draft = initialDraft
    self.original = initialDraft
    if request.kind == .note {
      self.noteScopeBasis = request.basis
    }
  }

  public func modeAndIdentityPermitPublish(modelSelectionAllowed: Bool = true) -> Bool {
    guard ![.message, .reply].contains(activeRequest.kind) || draft.recipient != model.actor?.id
    else {
      return false
    }
    guard modelSelectionAllowed else { return false }
    return session.manualAvailable
      || (session.foreground && activeRequest.kind == .messageRead && model.messageReadAvailable)
      || (session.foreground && [.signInRequest, .usageReset].contains(activeRequest.kind)
        && model.founderAgentControlsAvailable)
      || (session.foreground && model.connected && model.actor?.founder == true
        && activeRequest.kind == .mode && draft.choice == "manual")
  }

  public func canPublish(modelSelectionAllowed: Bool = true) -> Bool {
    guard !hasUnresolvedDraft else { return false }
    if initialRequest.kind == .note {
      guard !needsNoteReconciliation, activeRequest.reviewedRevision != nil else {
        return false
      }
    }
    return modeAndIdentityPermitPublish(modelSelectionAllowed: modelSelectionAllowed)
  }

  static func decodeSavedDraft(
    _ value: JSONValue, matching initialRequest: EditorRequest
  ) throws -> DecodedPhoneDraft {
    if let object = value.object, let rawFields = object["fields"] {
      if object["request"] != nil {
        let decoded = try JSONDecoder().decode(SavedPhoneEditorDraft.self, from: value.encoded())
        guard decoded.request.kind == initialRequest.kind,
          decoded.request.target == initialRequest.target
        else {
          throw CLIFailure.invalid("The saved draft belongs to a different action.")
        }
        return DecodedPhoneDraft(
          fields: decoded.fields,
          savedBasis: decoded.request.basis == .null ? nil : decoded.request.basis,
          hasExplicitEnvelope: true)
      }
      if let rawKind = object["kind"]?.string, rawKind != initialRequest.kind.rawValue {
        throw CLIFailure.invalid("The saved draft belongs to a different action.")
      }
      if let rawTarget = object["target"]?.string, rawTarget != initialRequest.target {
        throw CLIFailure.invalid("The saved draft belongs to a different action.")
      }
      let fields = try JSONDecoder().decode(EditorDraft.self, from: rawFields.encoded())
      let basis = object["basis"] == .null ? nil : object["basis"]
      return DecodedPhoneDraft(fields: fields, savedBasis: basis, hasExplicitEnvelope: true)
    }
    let legacyFields = try JSONDecoder().decode(EditorDraft.self, from: value.encoded())
    return DecodedPhoneDraft(fields: legacyFields, savedBasis: nil, hasExplicitEnvelope: false)
  }

  public func restore() async {
    binding = model.binding
    do {
      if let binding,
        let saved = try await model.privateStore.draft(key: draftKey, binding: binding)
      {
        guard !Task.isCancelled else { return }
        let decoded = try Self.decodeSavedDraft(saved, matching: initialRequest)
        draft = decoded.fields
        restored = true
        if initialRequest.kind == .note {
          noteScopeBasis = initialRequest.basis ?? decoded.savedBasis
          let latestNote = await fetchLatestNoteForRestore()
          guard !Task.isCancelled else { return }
          let savedRevision = decoded.savedBasis?["revision"]?.integer
          let latestRevision = latestNote?["revision"]?.integer
          if let savedBasis = decoded.savedBasis,
            let savedRevision,
            let latestRevision,
            savedRevision == latestRevision
          {
            activeRequest.basis = savedBasis
            currentNote = nil
            needsNoteReconciliation = false
          } else {
            activeRequest.basis = savedRevision != nil ? decoded.savedBasis : nil
            currentNote = latestNote
            needsNoteReconciliation = true
          }
          if model.editor?.id == initialRequest.id {
            model.editor?.basis = activeRequest.basis
          }
        }
      } else if initialRequest.kind == .note {
        noteScopeBasis = initialRequest.basis
        if initialRequest.reviewedRevision == nil {
          currentNote = await fetchLatestNoteForRestore()
          guard !Task.isCancelled else { return }
          needsNoteReconciliation = true
        }
      }
      guard !Task.isCancelled else { return }
      if activeRequest.kind == .signInRequest && model.connected && model.projects.isEmpty {
        await model.load(ReadQuery(.projects))
      }
      guard !Task.isCancelled else { return }
      loaded = true
      model.setDraftFlusher { [weak self] in
        guard let self else { return }
        if self.dirty {
          try await self.persist()
        }
      }
    } catch {
      failure = error.localizedDescription
    }
  }

  public func persist() async throws {
    guard loaded, let binding else { return }
    let payload = SavedPhoneEditorDraft(request: activeRequest, fields: draft)
    let value = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(payload))
    try await model.privateStore.saveDraft(value, key: draftKey, binding: binding)
  }

  public func scheduleAutosave() {
    guard loaded else { return }
    autosave?.cancel()
    autosave = Task { [weak self] in
      do {
        try await Task.sleep(for: .milliseconds(300))
        guard let self, !Task.isCancelled else { return }
        try await self.persist()
      } catch is CancellationError {
      } catch {
        self?.failure = error.localizedDescription
      }
    }
  }

  public func joinAutosave() async {
    let pending = autosave
    autosave = nil
    pending?.cancel()
    await pending?.value
  }

  public func teardown() {
    autosave?.cancel()
    autosave = nil
    model.setDraftFlusher(nil)
    model.setEditorCancellation(nil)
  }

  public func discard() async -> Bool {
    await joinAutosave()
    do {
      if loaded, let binding {
        try await model.privateStore.deleteDraft(key: draftKey, binding: binding)
      }
      return true
    } catch {
      failure = error.localizedDescription
      return false
    }
  }

  public func keepAndClose() async -> Bool {
    await joinAutosave()
    do {
      try await persist()
      return true
    } catch {
      failure = error.localizedDescription
      return false
    }
  }

  public func refreshCurrentNote() async {
    guard initialRequest.kind == .note else { return }
    do {
      let inspection = try makeNoteInspectionMutation()
      guard let fresh = try await model.inspectBasis(inspection) else {
        throw CLIFailure.protocolError("Current note record was not returned.")
      }
      currentNote = fresh
      noteScopeBasis = fresh
      failure = nil
      let freshRevision = fresh["revision"]?.integer
      if savedNoteBasisRevision == nil || savedNoteBasisRevision != freshRevision {
        needsNoteReconciliation = true
      }
    } catch {
      failure = error.localizedDescription
    }
  }

  @discardableResult
  public func reconcileWithCurrentNote() async -> Bool {
    guard initialRequest.kind == .note else { return false }
    await joinAutosave()
    guard !hasUnresolvedDraft else {
      failure =
        "This draft has an unresolved dispatched action. Reconcile the original operation in Diagnostics first."
      return false
    }
    guard let targetNote = currentNote, targetNote["revision"]?.integer != nil else {
      failure = "Refresh and review the current note revision before reconciling."
      return false
    }
    activeRequest.basis = targetNote
    noteScopeBasis = targetNote
    if model.editor?.id == initialRequest.id {
      model.editor?.basis = targetNote
    }
    needsNoteReconciliation = false
    currentNote = nil
    failure = nil
    do {
      try await persist()
      return true
    } catch {
      failure = error.localizedDescription
      return false
    }
  }

  @discardableResult
  public func publish(prepareDraft: (() throws -> Void)? = nil) async -> Bool {
    guard !saving else { return false }
    if initialRequest.kind == .note
      && (needsNoteReconciliation || activeRequest.reviewedRevision == nil)
    {
      failure = "Compare the current note and explicitly reconcile changes before publishing."
      return false
    }
    saving = true
    defer { saving = false }
    await joinAutosave()
    do {
      if loaded, binding != nil {
        try await persist()
      }
      try prepareDraft?()
      let mutation = try draft.mutation(for: activeRequest)
      _ = try await model.perform(mutation, draftKey: draftKey)
      if let binding {
        try await model.privateStore.deleteDraft(key: draftKey, binding: binding)
      }
      failure = nil
      return true
    } catch let cliFailure as CLIFailure {
      failure = cliFailure.localizedDescription
      if initialRequest.kind == .note && cliFailure.code == "conflict" {
        needsNoteReconciliation = true
        await loadConflictNotePreservingFailure(cliFailure.localizedDescription)
      }
      return false
    } catch {
      failure = error.localizedDescription
      return false
    }
  }

  private func loadConflictNotePreservingFailure(_ originalFailure: String) async {
    if let inspection = try? makeNoteInspectionMutation(),
      let fresh = try? await model.inspectBasis(inspection)
    {
      currentNote = fresh
      noteScopeBasis = fresh
    }
    failure = originalFailure
  }

  private func fetchLatestNoteForRestore() async -> JSONValue? {
    guard model.connected,
      let inspection = try? makeNoteInspectionMutation(),
      let fresh = try? await model.inspectBasis(inspection)
    else {
      return nil
    }
    return fresh
  }

  private func makeNoteInspectionMutation() throws -> Mutation {
    let scope: String
    var targetID = ""
    if let basis = noteScopeBasis ?? activeRequest.basis ?? initialRequest.basis,
      let rawScope = basis["scope"]?.string, !rawScope.isEmpty
    {
      scope = rawScope
      if scope != "company", let rawTarget = basis["target_id"]?.string, !rawTarget.isEmpty {
        targetID = rawTarget
      }
    } else if initialRequest.target == "note_company" {
      scope = "company"
    } else if initialRequest.target.hasPrefix("note_agent_") {
      scope = "agent"
      targetID = String(initialRequest.target.dropFirst("note_".count))
    } else if initialRequest.target.hasPrefix("note_project_") {
      scope = "project"
      targetID = String(initialRequest.target.dropFirst("note_".count))
    } else if initialRequest.target.hasPrefix("agent_") {
      scope = "agent"
      targetID = initialRequest.target
    } else if initialRequest.target.hasPrefix("project_") {
      scope = "project"
      targetID = initialRequest.target
    } else {
      throw CLIFailure.invalid("Read the note scope and revision first.")
    }
    var fields: [String: JSONValue] = [
      "scope": .string(scope),
      "content": .string(""),
      "reason": .string("Inspect current note revision"),
    ]
    if scope != "company", !targetID.isEmpty {
      fields["target_id"] = .string(targetID)
    }
    return Mutation(.noteSet, body: .object(fields), revision: 0)
  }
}

actor PreviewFixtureNoteCLI: AgentCLI {
  private let preview = PreviewCLI()
  private let notesFileURL: URL
  private var observers: [UUID: AsyncThrowingStream<ObservationEvent, any Error>.Continuation] = [:]
  private var subscriptions: [ReadQuery] = []

  init(directory: URL) {
    self.notesFileURL = directory.appendingPathComponent("notes.json", isDirectory: false)
  }

  private func noteKey(scope: String, targetID: String) -> String {
    scope == "company" ? "company:" : "\(scope):\(targetID)"
  }

  private func loadOverrides() -> [String: JSONValue] {
    guard let data = try? Data(contentsOf: notesFileURL),
      let decoded = try? JSONDecoder().decode([String: JSONValue].self, from: data)
    else {
      return [:]
    }
    return decoded
  }

  private func saveOverrides(_ overrides: [String: JSONValue]) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(overrides)
    try data.write(to: notesFileURL, options: .atomic)
  }

  private func removeObserver(_ id: UUID) {
    observers.removeValue(forKey: id)
  }

  private func publishSubscriptions() async {
    for query in subscriptions {
      do {
        let response = try await self.query(query)
        for observer in observers.values {
          observer.yield(.snapshot(query, response))
        }
      } catch {
        let failure =
          (error as? CLIFailure) ?? .init(code: "internal", message: error.localizedDescription)
        for observer in observers.values {
          observer.yield(.failure(query, failure))
        }
      }
    }
  }

  func query(_ query: ReadQuery) async throws -> CLIResponse {
    if query.kind == .note {
      let key = noteKey(scope: query.scope, targetID: query.id)
      let overrides = loadOverrides()
      if let stored = overrides[key] {
        try query.validate(stored)
        return CLIResponse(data: stored, operationID: nil, warnings: [])
      }
      let fallback = try await preview.query(query)
      var updated = overrides
      updated[key] = fallback.data
      try? saveOverrides(updated)
      return fallback
    }
    return try await preview.query(query)
  }

  func mutate(_ mutation: Mutation, operationID: String) async throws -> CLIResponse {
    if mutation.kind == .noteSet {
      let scope = try mutation.body.requiredString("scope")
      let targetID = scope == "company" ? "" : (mutation.body["target_id"]?.string ?? "")
      let key = noteKey(scope: scope, targetID: targetID)
      var overrides = loadOverrides()
      let current: JSONValue
      if let existing = overrides[key] {
        current = existing
      } else {
        current = try await preview.query(ReadQuery(.note, id: targetID, scope: scope)).data
      }
      let currentRevision = current["revision"]?.integer ?? 0
      guard let expected = mutation.revision, expected == currentRevision else {
        throw CLIFailure(
          code: "conflict",
          message:
            "The basis revision changed. Your draft is retained; review current versus draft before a new proposal."
        )
      }
      var nextObject = current.object ?? [:]
      nextObject["id"] = .string(scope == "company" ? "note_company" : "note_" + targetID)
      nextObject["scope"] = .string(scope)
      nextObject["target_id"] = .string(targetID)
      nextObject["content"] = mutation.body["content"] ?? .string("")
      nextObject["revision"] = .integer(currentRevision + 1)
      nextObject["updated_at"] = .integer(Int64(Date().timeIntervalSince1970))
      let updatedNote = JSONValue.object(nextObject)
      overrides[key] = updatedNote
      try saveOverrides(overrides)
      await publishSubscriptions()
      return CLIResponse(
        data: updatedNote,
        operationID: operationID,
        warnings: ["Preview change only; nothing was published or executed."])
    }
    let response = try await preview.mutate(mutation, operationID: operationID)
    await publishSubscriptions()
    return response
  }

  func watch(since: String?) async -> AsyncThrowingStream<JSONValue, any Error> {
    await preview.watch(since: since)
  }

  func observations() async -> AsyncThrowingStream<ObservationEvent, any Error> {
    let id = UUID()
    return AsyncThrowingStream { continuation in
      observers[id] = continuation
      continuation.yield(.connection(true))
      continuation.onTermination = { _ in Task { await self.removeObserver(id) } }
    }
  }

  func setSubscriptions(_ queries: [ReadQuery]) async throws {
    subscriptions = Array(Set(queries.filter(\.subscribable)))
    await publishSubscriptions()
  }

  func close() async {
    for observer in observers.values { observer.finish() }
    observers.removeAll()
    subscriptions.removeAll()
    await preview.close()
  }
}
