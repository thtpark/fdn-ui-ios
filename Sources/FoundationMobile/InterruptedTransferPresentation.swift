import CryptoKit
import Darwin
import Foundation
import FoundationCore

struct InterruptedTransferPresentation: Equatable, Sendable {
  enum Direction: String, Equatable, Sendable {
    case upload
    case download
    case unknown

    init(raw: String) {
      switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
      case "upload": self = .upload
      case "download": self = .download
      default: self = .unknown
      }
    }

    var badgeTitle: String {
      switch self {
      case .upload: "Upload"
      case .download: "Download"
      case .unknown: "Transfer"
      }
    }

    var symbolName: String {
      switch self {
      case .upload: "arrow.up.circle.fill"
      case .download: "arrow.down.circle.fill"
      case .unknown: "exclamationmark.arrow.triangle.2.circlepath"
      }
    }

    var sortRank: Int {
      switch self {
      case .upload: 0
      case .download: 1
      case .unknown: 2
      }
    }

    var voiceOverPrefix: String {
      switch self {
      case .upload: "Interrupted upload"
      case .download: "Interrupted download"
      case .unknown: "Interrupted transfer"
      }
    }

    var actionNoun: String {
      switch self {
      case .upload: "upload"
      case .download: "download"
      case .unknown: "transfer"
      }
    }
  }

  static let maxReasonCharacters = 180
  static let maxFileNameCharacters = 96
  static let absentReasonFallback = "Interrupted before completion; no failure reason recorded."

  let id: String
  let direction: Direction
  let fileName: String
  let reason: String
  let hasRecordedFailure: Bool
  let accessibilitySummaryLabel: String
  let reconcileAccessibilityLabel: String

  init(journal: FileTransferJournal, retryFailureOverride: String? = nil) {
    self.id = journal.id
    let resolvedDirection = Direction(raw: journal.direction)
    self.direction = resolvedDirection
    let resolvedName = Self.sanitizeFileName(from: journal)
    self.fileName = resolvedName

    let candidateReason: String?
    if let override = retryFailureOverride,
      !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    {
      candidateReason = override
    } else {
      candidateReason = journal.failure
    }

    let sanitized = Self.sanitizeFailureReason(candidateReason)
    self.reason = sanitized.text
    self.hasRecordedFailure = sanitized.hasRecordedFailure
    self.accessibilitySummaryLabel =
      "\(resolvedDirection.voiceOverPrefix), \(resolvedName). \(sanitized.text)"
    self.reconcileAccessibilityLabel =
      "Reconcile \(resolvedDirection.actionNoun) for \(resolvedName)"
  }

  static func sorted(journals: [FileTransferJournal]) -> [FileTransferJournal] {
    journals
      .filter { !$0.complete }
      .sorted { lhs, rhs in
        let lhsName = sanitizeFileName(from: lhs)
        let rhsName = sanitizeFileName(from: rhs)
        let nameOrder = lhsName.localizedStandardCompare(rhsName)
        if nameOrder != .orderedSame {
          return nameOrder == .orderedAscending
        }
        let lhsRank = Direction(raw: lhs.direction).sortRank
        let rhsRank = Direction(raw: rhs.direction).sortRank
        if lhsRank != rhsRank {
          return lhsRank < rhsRank
        }
        return lhs.id < rhs.id
      }
  }

  static func sanitizeFileName(from journal: FileTransferJournal) -> String {
    let rawDeclarationName = journal.declaration["name"]?.string?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let rawFileName = journal.file?["name"]?.string?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let chosen: String
    if let rawDeclarationName, !rawDeclarationName.isEmpty {
      chosen = rawDeclarationName
    } else if let rawFileName, !rawFileName.isEmpty {
      chosen = rawFileName
    } else {
      return "Unnamed file"
    }
    return sanitizeFileNameString(chosen)
  }

  static func sanitizeFileNameString(_ raw: String) -> String {
    let flattened = collapseWhitespace(raw)
    let components = flattened.split { $0 == "/" || $0 == "\\" }
      .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
    guard let leaf = components.last,
      leaf != ".",
      leaf != "..",
      !leaf.hasPrefix("source_ui_"),
      !leaf.hasPrefix(".download_"),
      !leaf.hasPrefix("transfer_ui_")
    else {
      return "Unnamed file"
    }
    let redacted = redactCredentialsAndPaths(in: leaf)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if redacted.isEmpty || redacted == "[local path]" || redacted == "[local file]" {
      return "Unnamed file"
    }
    if redacted.count <= maxFileNameCharacters {
      return redacted
    }
    let headCount = 56
    let tailCount = 32
    let head = String(redacted.prefix(headCount)).trimmingCharacters(in: .whitespaces)
    let tail = String(redacted.suffix(tailCount)).trimmingCharacters(in: .whitespaces)
    return "\(head)…\(tail)"
  }

  static func sanitizeErrorText(_ raw: String) -> String {
    let result = sanitizeFailureReason(raw)
    return result.hasRecordedFailure ? result.text : "Transfer failed; reconcile to check status."
  }

  static func sanitizeFailureReason(_ raw: String?) -> (text: String, hasRecordedFailure: Bool) {
    guard let raw else {
      return (absentReasonFallback, false)
    }
    let flattened = collapseWhitespace(raw)
    guard !flattened.isEmpty else {
      return (absentReasonFallback, false)
    }
    let redacted = collapseWhitespace(redactCredentialsAndPaths(in: flattened))
    guard !redacted.isEmpty else {
      return (absentReasonFallback, false)
    }
    return (truncateReason(redacted, limit: maxReasonCharacters), true)
  }

  private static func truncateReason(_ text: String, limit: Int) -> String {
    guard text.count > limit, limit > 8 else { return text }
    let budget = limit - 1
    let prefix = String(text.prefix(budget))
    if let spaceIdx = prefix.lastIndex(of: " "),
      prefix.distance(from: prefix.startIndex, to: spaceIdx) >= max(16, budget - 28)
    {
      let candidate = String(prefix[..<spaceIdx])
        .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",;:")))
      if !candidate.isEmpty {
        return candidate + "…"
      }
    }
    return prefix.trimmingCharacters(in: .whitespaces) + "…"
  }

  private static func collapseWhitespace(_ raw: String) -> String {
    var scalars = String.UnicodeScalarView()
    scalars.reserveCapacity(raw.unicodeScalars.count)
    var lastWasSpace = true
    for scalar in raw.unicodeScalars {
      if CharacterSet.whitespacesAndNewlines.contains(scalar)
        || CharacterSet.controlCharacters.contains(scalar)
      {
        if !lastWasSpace {
          scalars.append(" ")
          lastWasSpace = true
        }
      } else {
        scalars.append(scalar)
        lastWasSpace = false
      }
    }
    return String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static let redactionRules: [(regex: NSRegularExpression, template: String)] = {
    let specs: [(String, String, NSRegularExpression.Options)] = [
      (
        #"-----BEGIN [A-Z0-9 ]*KEY-----[\s\S]*?(?:-----END [A-Z0-9 ]*KEY-----|$)"#,
        "[redacted credential]",
        []
      ),
      (
        #"\b(?:ssh-(?:rsa|ed25519|dss)|ecdsa-sha2-nistp\d+)\s+[A-Za-z0-9+/=]{16,}"#,
        "[redacted credential]",
        [.caseInsensitive]
      ),
      (
        #"([A-Za-z][A-Za-z0-9+.-]*://)[^\s/@]+@"#,
        "$1[redacted credential]@",
        []
      ),
      (
        #"([?&](?:access_token|refresh_token|id_token|auth_token|session_token|token|api_key|apikey|api-key|key|secret|client_secret|password|passwd|pwd|passphrase|sig|signature|x-amz-signature|x-amz-credential|x-amz-security-token|x-goog-signature|auth|authorization|cookie|bootstrap|bootstrap_url)=)[^&\s"'”)\],;]+"#,
        "$1[redacted]",
        [.caseInsensitive]
      ),
      (
        #"\b(proxy-authorization|authorization|set-cookie|cookie|x-api-key|x-auth-token)\s*[:=]\s*(?:"[^"]*"|'[^']*'|Bearer\s+[^\s,;)\]}]+|Basic\s+[^\s,;)\]}]+|Digest\s+[^\s,;)\]}]+|[^\s,;)\]}]+)"#,
        "$1: [redacted credential]",
        [.caseInsensitive]
      ),
      (
        #"\b(?:bearer|basic|digest)\s+[A-Za-z0-9._~+/=-]{6,}"#,
        "[redacted credential]",
        [.caseInsensitive]
      ),
      (
        #"(--(?:private-key|ssh-key|api-key|access-token|refresh-token|auth-token|session-token|client-secret|bootstrap-url|passphrase|password|passwd|secret|token|credential|identity-file))\s+(?:"[^"]*"|'[^']*'|[^\s,;)\]}]+)"#,
        "$1 [redacted]",
        [.caseInsensitive]
      ),
      (
        #"["']?\b(private_key|private-key|privatekey|ssh_key|ssh-key|api_key|api-key|apikey|access_token|access-token|refresh_token|refresh-token|id_token|auth_token|session_token|client_secret|client-secret|bootstrap_url|bootstrap-url|passphrase|password|passwd|pwd|secret|token|credential|credentials)\b["']?\s*[:=]\s*(?:"[^"]*"|'[^']*'|[^\s,;)\]}]+)"#,
        "$1=[redacted]",
        [.caseInsensitive]
      ),
      (
        #"\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b"#,
        "[redacted credential]",
        []
      ),
      (
        #"\b(?:sk-(?:ant-|proj-|live-|test-)?[A-Za-z0-9_-]{12,}|gh[pousr]_[A-Za-z0-9]{16,}|github_pat_[A-Za-z0-9_]{16,}|AIza[0-9A-Za-z_-]{20,}|(?:AKIA|ASIA)[0-9A-Z]{16}|xox[baprs]-[A-Za-z0-9-]{10,})\b"#,
        "[redacted credential]",
        []
      ),
      (
        #"["'“](?:file://|~/|\.\.?/|[A-Za-z]:\\|/(?:Users|private|var|tmp|etc|opt|home|Volumes|Library|System|Applications|Developer|[A-Za-z0-9._~+-]+/))[^"'”]+["'”]"#,
        "[local path]",
        []
      ),
      (
        #"\bfile://[^\s"'”)\],;]+"#,
        "[local path]",
        [.caseInsensitive]
      ),
      (
        #"(?<![A-Za-z0-9_])~/(?:Application Support|Mobile Documents|Shared Containers|Group Containers|iCloud Drive|[A-Za-z0-9._~+/-])+"#,
        "[local path]",
        []
      ),
      (
        #"(?<![A-Za-z0-9_.])\.\.?/[A-Za-z0-9._~+/-]+"#,
        "[local path]",
        []
      ),
      (
        #"(?:(?<![A-Za-z0-9_])[A-Za-z]:\\(?:[^\s"'”)\],;:]+)|\\\\[A-Za-z0-9._-]+\\[^\s"'”)\],;:]+)"#,
        "[local path]",
        []
      ),
      (
        #"(?<![A-Za-z0-9_/])(?!//)(?:/(?:Users|private|var|tmp|etc|opt|home|Volumes|Library|System|Applications|Developer)(?:/(?:Application Support|Mobile Documents|Shared Containers|Group Containers|iCloud Drive|[A-Za-z0-9._~+-]+))*|/(?:[A-Za-z0-9._~+-]+/)+[A-Za-z0-9._~+-]*)"#,
        "[local path]",
        []
      ),
      (
        #"(?:\b(?:source_ui_[0-9a-f-]+|transfer_ui_[0-9a-f-]+(?:\.json)?|draft_[0-9a-f]{16,}(?:\.json)?|files_[0-9a-f]{16,})\b|(?<![A-Za-z0-9])\.download_[0-9a-f-]+)"#,
        "[local file]",
        [.caseInsensitive]
      ),
    ]
    return specs.compactMap { pattern, template, options in
      guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
        return nil
      }
      return (regex, template)
    }
  }()

  private static func redactCredentialsAndPaths(in input: String) -> String {
    var current = input
    for rule in redactionRules {
      let range = NSRange(current.startIndex..<current.endIndex, in: current)
      current = rule.regex.stringByReplacingMatches(
        in: current, options: [], range: range, withTemplate: rule.template)
    }
    return current
  }
}

struct TransferFixtureControl: Codable, Sendable {
  struct SeedJournal: Codable, Sendable {
    var id: String
    var direction: String
    var name: String
    var mediaType: String
    var contentUTF8: String
    var fileID: String?
    var failure: String?
    var createRetainedLocalFile: Bool
  }

  var mode: String
  var failResumeMessage: String?
  var seedJournals: [SeedJournal]

  init(
    mode: String = "manual",
    failResumeMessage: String? = nil,
    seedJournals: [SeedJournal] = []
  ) {
    self.mode = mode
    self.failResumeMessage = failResumeMessage
    self.seedJournals = seedJournals
  }
}

actor TransferRecoveryFixtureCLI: AgentCLI {
  private let preview = PreviewCLI()
  private let directory: URL
  private var observers: [UUID: AsyncThrowingStream<ObservationEvent, any Error>.Continuation] = [:]
  private var subscriptions: [ReadQuery] = []
  private var stagedFiles: [String: JSONValue] = [:]
  private var nextFileOrdinal = 1

  init(directory: URL) {
    self.directory = directory
  }

  private var controlURL: URL {
    directory.appendingPathComponent("transfer_fixture.json", isDirectory: false)
  }

  private var filesURL: URL {
    directory.appendingPathComponent("transfer_files.json", isDirectory: false)
  }

  static func identityJSON() -> JSONValue {
    .object([
      "agent_id": .string(PreviewIDs.mira),
      "device_id": .string("device_preview_mac"),
      "device_name": .string("Preview Mac"),
      "instance_id": .string("foundation_preview"),
      "generation": .integer(1),
      "owner_generation": .integer(1),
      "state": .string("active"),
      "assurance": .string("Disposable transfer recovery fixture"),
    ])
  }

  static func makeJournal(
    id: String,
    binding: IdentityBinding,
    settings: ConnectionSettings,
    direction: String,
    declaration: JSONValue,
    source: String? = nil,
    file: JSONValue? = nil,
    offset: Int64 = 0,
    complete: Bool = false,
    failure: String? = nil
  ) throws -> FileTransferJournal {
    struct Payload: Encodable {
      let id: String
      let binding: IdentityBinding
      let settings: ConnectionSettings
      let direction: String
      let declaration: JSONValue
      let source: String?
      let file: JSONValue?
      let offset: Int64
      let chunks: [FileTransferJournal.ChunkReceipt]
      let complete: Bool
      let failure: String?
    }
    let encoded = try JSONEncoder().encode(
      Payload(
        id: id,
        binding: binding,
        settings: settings,
        direction: direction,
        declaration: declaration,
        source: source,
        file: file,
        offset: offset,
        chunks: [],
        complete: complete,
        failure: failure
      ))
    return try JSONDecoder().decode(FileTransferJournal.self, from: encoded)
  }

  static func seedStoreIfNeeded(
    store: PrivateStore,
    settings: ConnectionSettings,
    directory: URL
  ) async throws {
    let marker = directory.appendingPathComponent(".seeded", isDirectory: false)
    if FileManager.default.fileExists(atPath: marker.path) {
      return
    }
    let controlURL = directory.appendingPathComponent("transfer_fixture.json", isDirectory: false)
    guard let raw = try? Data(contentsOf: controlURL),
      let control = try? JSONDecoder().decode(TransferFixtureControl.self, from: raw)
    else {
      return
    }
    let binding = try IdentityBinding(identityJSON())
    let transferDir = try await store.transferDirectory(binding: binding)
    var initialFiles: [JSONValue] = []
    let now = Int64(Date().timeIntervalSince1970)

    for (idx, item) in control.seedJournals.enumerated() {
      let bytes = Data(item.contentUTF8.utf8)
      let sha = FileAttachment.digest(bytes)
      let size = Int64(bytes.count)
      if item.direction.lowercased() == "upload" {
        let sourceName = "source_" + item.id
        if item.createRetainedLocalFile {
          try writePrivateFile(bytes, to: transferDir.appendingPathComponent(sourceName))
        }
        let declaration: JSONValue = .object([
          "name": .string(item.name),
          "media_type": .string(item.mediaType),
          "size": .integer(size),
          "sha256": .string(sha),
          "delete_after_download": .bool(false),
        ])
        let journal = try makeJournal(
          id: item.id,
          binding: binding,
          settings: settings,
          direction: item.direction,
          declaration: declaration,
          source: sourceName,
          failure: item.failure
        )
        try await store.saveTransfer(journal)
      } else {
        let resolvedFileID =
          item.fileID
          ?? String(format: "file_d071%028x", idx + 1)
        let suffix = Self.cacheSuffix(mediaType: item.mediaType)
        if item.createRetainedLocalFile {
          let cachedName = resolvedFileID + "_" + sha + suffix
          try writePrivateFile(bytes, to: transferDir.appendingPathComponent(cachedName))
        }
        let attachmentName = String(
          item.name.split { $0 == "/" || $0 == "\\" }.last.map(String.init) ?? "file.bin"
        ).prefix(240)
        let safeAttachmentName = attachmentName.isEmpty ? "file.bin" : String(attachmentName)
        let fileObject: JSONValue = .object([
          "id": .string(resolvedFileID),
          "name": .string(safeAttachmentName),
          "media_type": .string(item.mediaType),
          "size": .integer(size),
          "sha256": .string(sha),
          "owner_id": .string(PreviewIDs.atlas),
          "state": .string("ready"),
          "team_readable": .bool(true),
          "revision": .integer(1),
          "created_at": .integer(now - 120),
          "finalized_at": .integer(now - 120),
          "published_at": .integer(now - 120),
        ])
        let attachmentOnly: JSONValue = .object([
          "id": .string(resolvedFileID),
          "name": .string(safeAttachmentName),
          "media_type": .string(item.mediaType),
          "size": .integer(size),
          "sha256": .string(sha),
        ])
        initialFiles.append(fileObject)
        let journal = try makeJournal(
          id: item.id,
          binding: binding,
          settings: settings,
          direction: item.direction,
          declaration: attachmentOnly,
          file: attachmentOnly,
          failure: item.failure
        )
        try await store.saveTransfer(journal)
      }
    }

    let filesURL = directory.appendingPathComponent("transfer_files.json", isDirectory: false)
    if !FileManager.default.fileExists(atPath: filesURL.path), !initialFiles.isEmpty {
      let encoded = try JSONEncoder().encode(initialFiles)
      try encoded.write(to: filesURL, options: .atomic)
    }
    try Data("1".utf8).write(to: marker, options: .atomic)
  }

  private static func cacheSuffix(mediaType: String) -> String {
    if mediaType == "video/mp4" { return ".mp4" }
    if mediaType == "video/quicktime" { return ".mov" }
    if mediaType == "video/webm" { return ".webm" }
    if ["image/png", "image/jpeg", "image/gif", "image/webp"].contains(mediaType) {
      return "." + (mediaType == "image/jpeg" ? "jpg" : String(mediaType.dropFirst(6)))
    }
    return ".bin"
  }

  private static func writePrivateFile(_ data: Data, to url: URL) throws {
    _ = unlink(url.path)
    let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
    guard fd >= 0 else {
      throw CLIFailure(
        code: "storage",
        message: "Create fixture file failed: \(String(cString: strerror(errno))).")
    }
    defer { Darwin.close(fd) }
    try data.withUnsafeBytes { raw in
      guard let base = raw.baseAddress else { return }
      var written = 0
      while written < raw.count {
        let n = Darwin.write(fd, base.advanced(by: written), raw.count - written)
        if n < 0 && errno == EINTR { continue }
        guard n > 0 else {
          throw CLIFailure(code: "storage", message: "Write fixture file failed.")
        }
        written += n
      }
    }
  }

  private func loadControl() -> TransferFixtureControl {
    guard let data = try? Data(contentsOf: controlURL),
      let decoded = try? JSONDecoder().decode(TransferFixtureControl.self, from: data)
    else {
      return TransferFixtureControl()
    }
    return decoded
  }

  private func loadFiles() -> [JSONValue] {
    guard let data = try? Data(contentsOf: filesURL),
      let decoded = try? JSONDecoder().decode([JSONValue].self, from: data)
    else {
      return []
    }
    return decoded
  }

  private func saveFiles(_ items: [JSONValue]) throws {
    let data = try JSONEncoder().encode(items)
    try data.write(to: filesURL, options: .atomic)
  }

  private func applyMode(_ mode: String, to agent: JSONValue) -> JSONValue {
    guard var obj = agent.object else { return agent }
    if obj["id"]?.string == PreviewIDs.mira {
      obj["mode"] = .string(mode)
    }
    return .object(obj)
  }

  func query(_ query: ReadQuery) async throws -> CLIResponse {
    let control = loadControl()
    switch query.kind {
    case .identity:
      return CLIResponse(data: Self.identityJSON(), operationID: nil, warnings: [])
    case .status:
      let base = try await preview.query(query)
      var root = base.data.object ?? [:]
      if let agent = root["agent"] {
        root["agent"] = applyMode(control.mode, to: agent)
      }
      if var local = root["local"]?.object, var work = local["work"]?.object {
        work["mode"] = .string(control.mode)
        local["work"] = .object(work)
        root["local"] = .object(local)
      }
      return CLIResponse(data: .object(root), operationID: nil, warnings: [])
    case .work:
      let base = try await preview.query(query)
      var local = base.data.object ?? [:]
      if var work = local["work"]?.object {
        work["mode"] = .string(control.mode)
        local["work"] = .object(work)
      }
      return CLIResponse(data: .object(local), operationID: nil, warnings: [])
    case .agents:
      let base = try await preview.query(query)
      let items = (base.data.array ?? []).map { applyMode(control.mode, to: $0) }
      return CLIResponse(data: .array(items), operationID: nil, warnings: [])
    case .agent:
      let base = try await preview.query(query)
      return CLIResponse(
        data: applyMode(control.mode, to: base.data), operationID: nil, warnings: [])
    case .files:
      let items = loadFiles()
      return CLIResponse(data: .object(["items": .array(items)]), operationID: nil, warnings: [])
    case .file:
      let all = loadFiles()
      if let match = all.first(where: { $0.id == query.id }) ?? stagedFiles[query.id] {
        return CLIResponse(data: match, operationID: nil, warnings: [])
      }
      throw CLIFailure(code: "not-found", message: "Fixture file not found.")
    default:
      return try await preview.query(query)
    }
  }

  func mutate(_ mutation: Mutation, operationID: String) async throws -> CLIResponse {
    let control = loadControl()
    switch mutation.kind {
    case .fileBegin, .filePutChunk, .fileFinalize, .fileDownloaded:
      if let failMessage = control.failResumeMessage, !failMessage.isEmpty {
        throw CLIFailure(code: "unavailable", message: failMessage)
      }
    default:
      break
    }

    let now = Int64(Date().timeIntervalSince1970)
    switch mutation.kind {
    case .fileBegin:
      let fileID = String(format: "file_f170%028x", nextFileOrdinal)
      nextFileOrdinal += 1
      let staged: JSONValue = .object([
        "id": .string(fileID),
        "name": mutation.body["name"] ?? .string("file.bin"),
        "media_type": mutation.body["media_type"] ?? .string("application/octet-stream"),
        "size": mutation.body["size"] ?? .integer(0),
        "sha256": mutation.body["sha256"] ?? .string(String(repeating: "0", count: 64)),
        "owner_id": .string(PreviewIDs.mira),
        "state": .string("uploading"),
        "uploaded_bytes": .integer(0),
        "revision": .integer(1),
        "created_at": .integer(now),
      ])
      stagedFiles[fileID] = staged
      return CLIResponse(data: staged, operationID: operationID, warnings: [])

    case .filePutChunk:
      guard let staged = stagedFiles[mutation.target]?.object,
        let encoded = mutation.body["data"]?.string,
        let chunkData = Data(base64Encoded: encoded),
        let offset = mutation.body["offset"]?.integer
      else {
        throw CLIFailure.protocolError("Invalid fixture chunk upload.")
      }
      let nextOffset = offset + Int64(chunkData.count)
      var updated = staged
      updated["uploaded_bytes"] = .integer(nextOffset)
      stagedFiles[mutation.target] = .object(updated)
      let receipt: JSONValue = .object([
        "file_id": .string(mutation.target),
        "uploaded_bytes": .integer(nextOffset),
      ])
      return CLIResponse(data: receipt, operationID: operationID, warnings: [])

    case .fileFinalize:
      guard var staged = stagedFiles[mutation.target]?.object else {
        throw CLIFailure.protocolError("Missing staged fixture upload.")
      }
      staged["state"] = .string("ready")
      staged["finalized_at"] = .integer(now)
      let finalized = JSONValue.object(staged)
      stagedFiles[mutation.target] = finalized
      var current = loadFiles().filter { $0.id != mutation.target }
      current.insert(finalized, at: 0)
      try saveFiles(current)
      await publishSubscriptions()
      return CLIResponse(data: finalized, operationID: operationID, warnings: [])

    case .fileDownloaded:
      let receipt: JSONValue = .object([
        "file_id": .string(mutation.target),
        "reader_id": .string(PreviewIDs.mira),
        "sha256": mutation.body["sha256"] ?? .string(""),
        "size": mutation.body["size"] ?? .integer(0),
        "content_deleted": .bool(false),
      ])
      await publishSubscriptions()
      return CLIResponse(data: receipt, operationID: operationID, warnings: [])

    default:
      let response = try await preview.mutate(mutation, operationID: operationID)
      await publishSubscriptions()
      return response
    }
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

  private func removeObserver(_ id: UUID) {
    observers.removeValue(forKey: id)
  }

  private func publishSubscriptions() async {
    for query in subscriptions {
      if let response = try? await self.query(query) {
        for observer in observers.values {
          observer.yield(.snapshot(query, response))
        }
      }
    }
  }
}
