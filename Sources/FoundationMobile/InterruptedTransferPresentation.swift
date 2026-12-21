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

  enum SafeReasonCategory: String, CaseIterable, Equatable, Sendable {
    case storageLimit =
      "Transfer stopped because storage space or the file size limit was exceeded."
    case verification =
      "Transfer verification or receipt check failed; local details hidden."
    case accessDenied =
      "Access or authentication was denied during transfer; private details hidden."
    case localFileUnavailable =
      "Local transfer file could not be accessed; private path details hidden."
    case connectionOrRelay =
      "Connection or relay error interrupted the transfer; private details hidden."
    case fallback =
      "Transfer failed; diagnostic details hidden to protect private paths or credentials."
  }

  static let maxReasonCharacters = 180
  static let maxFileNameCharacters = 96
  static let absentReasonFallback = "Interrupted before completion; no failure reason recorded."
  static let safeErrorFallback = "Transfer failed; reconcile to check status."
  static let unsafeReasonFallback = SafeReasonCategory.fallback.rawValue

  let id: String
  let direction: Direction
  let fileName: String
  let fullFileName: String
  let reason: String
  let hasRecordedFailure: Bool
  let accessibilitySummaryLabel: String
  let reconcileAccessibilityLabel: String

  init(journal: FileTransferJournal, retryFailureOverride: String? = nil) {
    self.id = journal.id
    let resolvedDirection = Direction(raw: journal.direction)
    self.direction = resolvedDirection
    let resolvedFullName = Self.sanitizeFullFileName(from: journal)
    let resolvedCompactName = Self.abbreviateFileName(resolvedFullName)
    self.fullFileName = resolvedFullName
    self.fileName = resolvedCompactName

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
      "\(resolvedDirection.voiceOverPrefix), \(resolvedCompactName). \(sanitized.text)"
    self.reconcileAccessibilityLabel =
      "Reconcile \(resolvedDirection.actionNoun) for \(resolvedCompactName)"
  }

  static func sorted(journals: [FileTransferJournal]) -> [FileTransferJournal] {
    journals
      .filter { !$0.complete }
      .sorted { lhs, rhs in
        let lhsName = sanitizeFullFileName(from: lhs)
        let rhsName = sanitizeFullFileName(from: rhs)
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

  static func sanitizeFullFileName(from journal: FileTransferJournal) -> String {
    let rawDeclarationName = journal.declaration["name"]?.string?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let rawFileName = journal.file?["name"]?.string?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let hasDeclarationName = (rawDeclarationName?.isEmpty == false)
    let hasFileName = (rawFileName?.isEmpty == false)
    if let rawDeclarationName, hasDeclarationName {
      let sanitizedDeclaration = sanitizeFullFileNameString(rawDeclarationName)
      guard sanitizedDeclaration != "Unnamed file" else {
        return "Unnamed file"
      }
      if let rawFileName, hasFileName, sanitizeFullFileNameString(rawFileName) == "Unnamed file" {
        return "Unnamed file"
      }
      return sanitizedDeclaration
    }
    if let rawFileName, hasFileName {
      return sanitizeFullFileNameString(rawFileName)
    }
    return "Unnamed file"
  }

  static func sanitizeFileName(from journal: FileTransferJournal) -> String {
    abbreviateFileName(sanitizeFullFileName(from: journal))
  }

  static func sanitizeFullFileNameString(_ raw: String) -> String {
    let flattened = collapseWhitespace(raw)
    guard !flattened.isEmpty,
      !flattened.hasSuffix("/"),
      !flattened.hasSuffix("\\"),
      !matchesRegex(encodedPathSeparatorRegex, in: flattened),
      !containsExplicitCredentialOrInternalIdentifier(in: flattened)
    else {
      return "Unnamed file"
    }
    let components = flattened.split { $0 == "/" || $0 == "\\" }
      .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
    guard let leaf = components.last,
      leaf != ".",
      leaf != "..",
      !leaf.hasPrefix("."),
      !leaf.hasPrefix("source_ui_"),
      !leaf.hasPrefix("transfer_ui_"),
      !leaf.hasPrefix("draft_"),
      !leaf.hasPrefix("files_"),
      !containsExplicitCredentialOrInternalIdentifier(in: leaf)
    else {
      return "Unnamed file"
    }
    return leaf
  }

  static func abbreviateFileName(_ safeName: String, limit: Int = maxFileNameCharacters) -> String {
    guard safeName != "Unnamed file", safeName.count > limit, limit >= 16 else {
      return safeName
    }
    let headCount = limit == maxFileNameCharacters ? 56 : max(8, (limit - 1) * 56 / 88)
    let tailCount = limit == maxFileNameCharacters ? 32 : max(6, limit - 1 - headCount)
    let head = String(safeName.prefix(headCount)).trimmingCharacters(in: .whitespaces)
    let tail = String(safeName.suffix(tailCount)).trimmingCharacters(in: .whitespaces)
    return "\(head)…\(tail)"
  }

  static func sanitizeFileNameString(_ raw: String) -> String {
    abbreviateFileName(sanitizeFullFileNameString(raw))
  }

  static func redactedFileRecordForDisplay(_ value: JSONValue) -> JSONValue {
    guard var object = value.object else { return value }
    let rawName = object["name"]?.string ?? ""
    let safeFullName = sanitizeFullFileNameString(rawName)
    guard safeFullName != rawName else { return value }
    object["name"] = .string(safeFullName)
    return .object(object)
  }

  static func safeDisplayFileItem(for item: SharedFileItem) -> SharedFileItem {
    let safeFullName = sanitizeFullFileNameString(item.name)
    guard safeFullName != item.name else { return item }
    let redacted = redactedFileRecordForDisplay(item.raw)
    return SharedFileItem(redacted) ?? item
  }

  static func safeDisplayAttachment(for item: SharedFileItem) -> FileAttachment? {
    guard item.isReady else { return nil }
    let safeFullName = sanitizeFullFileNameString(item.name)
    if safeFullName == item.name {
      return item.attachment
    }
    return try? FileAttachment(redactedFileRecordForDisplay(item.raw))
  }

  static func safeKindDescription(for item: SharedFileItem, fullSafeName: String? = nil) -> String {
    let resolvedSafeName = fullSafeName ?? sanitizeFullFileNameString(item.name)
    guard resolvedSafeName == "Unnamed file" else {
      return item.kindDescription
    }
    let lowerMime = item.mediaType.lowercased()
    if lowerMime == "application/pdf" { return "PDF Document" }
    if lowerMime == "text/plain" { return "Plain Text" }
    if lowerMime == "text/markdown" { return "Markdown Document" }
    if lowerMime == "text/csv" { return "CSV Spreadsheet" }
    if lowerMime == "application/json" { return "JSON File" }
    if lowerMime.hasPrefix("image/") { return "Image" }
    if lowerMime.hasPrefix("video/") { return "Video" }
    if lowerMime.hasPrefix("text/") { return "Document" }
    return "Document"
  }

  static func deleteConfirmationButtonTitle(for item: SharedFileItem) -> String {
    let safeName = sanitizeFullFileNameString(item.name)
    return "Delete \"\(safeName)\""
  }

  static func deleteConfirmationMessage(for item: SharedFileItem) -> String {
    let safeName = sanitizeFullFileNameString(item.name)
    return "Deletes stored bytes for \(safeName); immutable references and receipts remain."
  }

  static func filteredFileItems(
    from rawItems: [JSONValue],
    location: SharedFileLocation = .all,
    search: String = "",
    sort: SharedFileSortField = .date,
    ascending: Bool = false,
    actorID: String? = nil,
    nameFor: (String?) -> String = { $0 ?? "" }
  ) -> [SharedFileItem] {
    filteredFileItems(
      from: SharedFileItem.items(from: rawItems),
      location: location,
      search: search,
      sort: sort,
      ascending: ascending,
      actorID: actorID,
      nameFor: nameFor
    )
  }

  static func filteredFileItems(
    from items: [SharedFileItem],
    location: SharedFileLocation = .all,
    search: String = "",
    sort: SharedFileSortField = .date,
    ascending: Bool = false,
    actorID: String? = nil,
    nameFor: (String?) -> String = { $0 ?? "" }
  ) -> [SharedFileItem] {
    let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
    let matched = items.filter { item in
      guard item.matches(location: location, actorID: actorID) else { return false }
      guard !query.isEmpty else { return true }
      let fullSafeName = sanitizeFullFileNameString(item.name)
      let safeKind = safeKindDescription(for: item, fullSafeName: fullSafeName)
      return fullSafeName.localizedCaseInsensitiveContains(query)
        || item.id.localizedCaseInsensitiveContains(query)
        || safeKind.localizedCaseInsensitiveContains(query)
        || nameFor(item.ownerID).localizedCaseInsensitiveContains(query)
        || (!item.transferTo.isEmpty
          && nameFor(item.transferTo).localizedCaseInsensitiveContains(query))
    }
    return matched.sorted { lhs, rhs in
      let lhsSafeName = sanitizeFullFileNameString(lhs.name)
      let rhsSafeName = sanitizeFullFileNameString(rhs.name)
      let ordered: Bool
      switch sort {
      case .date:
        if lhs.effectiveTimestamp != rhs.effectiveTimestamp {
          ordered = lhs.effectiveTimestamp < rhs.effectiveTimestamp
        } else {
          let cmp = lhsSafeName.localizedStandardCompare(rhsSafeName)
          ordered = cmp == .orderedSame ? lhs.id < rhs.id : cmp == .orderedAscending
        }
      case .name:
        let cmp = lhsSafeName.localizedStandardCompare(rhsSafeName)
        ordered = cmp == .orderedSame ? lhs.id < rhs.id : cmp == .orderedAscending
      case .size:
        if lhs.size != rhs.size {
          ordered = lhs.size < rhs.size
        } else {
          let cmp = lhsSafeName.localizedStandardCompare(rhsSafeName)
          ordered = cmp == .orderedSame ? lhs.id < rhs.id : cmp == .orderedAscending
        }
      case .kind:
        let lhsKind = safeKindDescription(for: lhs, fullSafeName: lhsSafeName)
        let rhsKind = safeKindDescription(for: rhs, fullSafeName: rhsSafeName)
        let cmp = lhsKind.localizedStandardCompare(rhsKind)
        if cmp != .orderedSame {
          ordered = cmp == .orderedAscending
        } else {
          let nameCmp = lhsSafeName.localizedStandardCompare(rhsSafeName)
          ordered = nameCmp == .orderedSame ? lhs.id < rhs.id : nameCmp == .orderedAscending
        }
      }
      return ascending ? ordered : !ordered
    }
  }

  static func sanitizeErrorText(_ raw: String) -> String {
    let result = sanitizeFailureReason(raw)
    return result.hasRecordedFailure ? result.text : safeErrorFallback
  }

  static func sanitizeFailureReason(_ raw: String?) -> (text: String, hasRecordedFailure: Bool) {
    guard let raw else {
      return (absentReasonFallback, false)
    }
    let flattened = collapseWhitespace(raw)
    guard !flattened.isEmpty else {
      return (absentReasonFallback, false)
    }
    if flattened == absentReasonFallback {
      return (absentReasonFallback, false)
    }
    if SafeReasonCategory(rawValue: flattened) != nil || flattened == safeErrorFallback {
      return (flattened, true)
    }
    if containsUnsafeDiagnosticContent(in: flattened) {
      return (categorizedSafeReason(for: flattened).rawValue, true)
    }
    return (truncateReason(flattened, limit: maxReasonCharacters), true)
  }

  static func categorizedSafeReason(for raw: String) -> SafeReasonCategory {
    let lower = raw.lowercased()
    if lower.contains("no space left")
      || lower.contains("disk full")
      || lower.contains("quota")
      || lower.contains("too large")
      || lower.contains("exceeds 1 gib")
      || lower.contains("limited to 1 gib")
    {
      return .storageLimit
    }
    if lower.contains("sha-256")
      || lower.contains("sha256")
      || lower.contains("checksum")
      || lower.contains("digest")
      || lower.contains("receipt rejected")
      || lower.contains("receipt omitted")
      || lower.contains("receipt does not match")
      || lower.contains("does not match")
      || lower.contains("verification failed")
    {
      return .verification
    }
    if lower.contains("permission denied")
      || lower.contains("operation not permitted")
      || lower.contains("don’t have permission")
      || lower.contains("don't have permission")
      || lower.contains("access denied")
      || lower.contains("unauthorized")
      || lower.contains("forbidden")
      || lower.contains("authentication")
      || matchesRegex(httpAuthDeniedRegex, in: lower)
    {
      return .accessDenied
    }
    if lower.contains("no such file")
      || lower.contains("not found")
      || lower.contains("missing")
      || lower.contains("couldn’t be opened")
      || lower.contains("couldn't be opened")
      || lower.contains("does not exist")
      || lower.contains("doesn't exist")
      || lower.contains("open transfer file")
      || lower.contains("inspect local")
      || lower.contains("inspect downloaded")
      || lower.contains("staging")
    {
      return .localFileUnavailable
    }
    if lower.contains("timed out")
      || lower.contains("timeout")
      || lower.contains("offline")
      || lower.contains("network")
      || lower.contains("connection")
      || lower.contains("relay")
      || lower.contains("unreachable")
      || lower.contains("unavailable")
      || lower.contains("chunk upload failed")
      || lower.contains("write failed")
      || matchesRegex(httpGatewayFailureRegex, in: lower)
    {
      return .connectionOrRelay
    }
    return .fallback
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

  private static let allowedSlashTermsRegex: NSRegularExpression? = try? NSRegularExpression(
    pattern: #"\b(?:bytes/offset|size/sha-256|http/(?:1\.[01]|2(?:\.0)?|3)|tcp/ip|tls/ssl|i/o)\b"#,
    options: [.caseInsensitive]
  )

  private static let httpAuthDeniedRegex: NSRegularExpression? = try? NSRegularExpression(
    pattern: #"\b(?:http(?:/\d(?:\.\d)?)?\s+|status\s*[:=]?\s*)(?:401|403)\b"#,
    options: [.caseInsensitive]
  )

  private static let httpGatewayFailureRegex: NSRegularExpression? = try? NSRegularExpression(
    pattern: #"\b(?:http(?:/\d(?:\.\d)?)?\s+|status\s*[:=]?\s*)(?:502|503|504)\b"#,
    options: [.caseInsensitive]
  )

  private static let explicitCredentialAndIdentifierRegexes: [NSRegularExpression] = {
    let specs: [(String, NSRegularExpression.Options)] = [
      (#"-----BEGIN [A-Z0-9 ]*KEY-----"#, []),
      (
        #"(?<![A-Za-z0-9])(?:ssh-(?:rsa|ed25519|dss)|ecdsa-sha2-nistp\d+)(?![A-Za-z0-9])"#,
        [.caseInsensitive]
      ),
      (#"(?<![A-Za-z0-9])(?:file|https?|ftp|sftp|ssh|ws|wss):"#, [.caseInsensitive]),
      (#"[^\s/:@]+:[^\s/@]+@[^\s/@]+"#, []),
      (#"[^\s/@]+@(?![1-9]\d*x\.[A-Za-z0-9]+(?=$|[\s/\\]))[^\s/@]+\.[A-Za-z]{2,}"#, []),
      (
        #"(?<![A-Za-z0-9])(?:proxy-authorization|www-authenticate|proxy-authenticate|set-cookie|x-api-key|x-goog-api-key|x-auth-token|x-access-token|x-session-token|x-csrf-token|x-xsrf-token|private-token)(?![A-Za-z0-9])"#,
        [.caseInsensitive]
      ),
      (
        #"(?<![A-Za-z0-9])(?:bearer|dpop|oauth|oauth2|apikey|ntlm|aws4-hmac-sha256)(?![A-Za-z0-9])"#,
        [.caseInsensitive]
      ),
      (
        #"(?<![A-Za-z0-9])(?:negotiate|authorization)(?:(?:\s+|%20)\S+|\s*[:=]|%3[aA]|%3[dD])"#,
        [.caseInsensitive]
      ),
      (
        #"(?<![A-Za-z0-9])basic(?:%20\S+|\s*[:=]|%3[aA]|%3[dD])"#,
        [.caseInsensitive]
      ),
      (
        #"(?<![A-Za-z0-9])(?!Basic\b)[Bb][Aa][Ss][Ii][Cc]\s+\S+"#,
        []
      ),
      (
        #"(?<![A-Za-z0-9])Basic\s+(?!(?:[A-Z][a-z]{2,}|Q[1-4])(?:\s+(?:[A-Z][a-z]{1,}|for|and|of|in|to|on|with|Q[1-4]|v\d+|\d{1,4}|\(\d{1,4}\)|-))*\.[A-Za-z0-9]{2,8}$)\S+"#,
        []
      ),
      (
        #"(?<![A-Za-z0-9])digest(?:(?:\s+|%20)[A-Za-z0-9_-]+\s*(?:=|%3[dD])|\s*(?:[:=]|%3[aA]|%3[dD])\s*\S+)"#,
        [.caseInsensitive]
      ),
      (
        #"(?<![A-Za-z0-9])(?:private[_ -]?key|ssh[_ -]?key|api[_ -]?key|access[_ -]?token|refresh[_ -]?token|id[_ -]?token|auth[_ -]?token|session[_ -]?token|client[_ -]?secret|bootstrap[_ -]?url|passphrase|password|passwd|pwd|secret|secrets|token|tokens|cookie|cookies|credential|credentials)(?![A-Za-z0-9])"#,
        [.caseInsensitive]
      ),
      (
        #"--(?:private[_-]?key|ssh[_-]?key|api[_-]?key|apikey|access[_-]?token|refresh[_-]?token|id[_-]?token|auth[_-]?token|session[_-]?token|client[_-]?secret|bootstrap[_-]?url|passphrase|password|passwd|pwd|secret|token|credential|credentials|identity[_-]?file|bearer|auth|cookie)(?![A-Za-z0-9])"#,
        [.caseInsensitive]
      ),
      (
        #"(?:[?&]|(?<![A-Za-z0-9]))(?:private[_-]?key|ssh[_-]?key|api[_-]?key|apikey|access[_-]?token|refresh[_-]?token|id[_-]?token|auth[_-]?token|session[_-]?token|client[_-]?secret|bootstrap|bootstrap[_-]?url|passphrase|password|passwd|pwd|secret|token|credential|credentials|sig|signature|auth|bearer|x-amz-[a-z0-9-]+|x-goog-[a-z0-9-]+)(?![A-Za-z0-9])["']?\s*[:=]"#,
        [.caseInsensitive]
      ),
      (
        #"(?<![A-Za-z0-9])(?:eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+|sk-[A-Za-z0-9_-]+|(?:sk|rk)_(?:live|test)_[A-Za-z0-9_-]+|whsec_[A-Za-z0-9_-]+|gh[pousr]_[A-Za-z0-9_]+|github_pat_[A-Za-z0-9_]+|glpat-[A-Za-z0-9_-]+|AIza[0-9A-Za-z_-]+|AKIA[0-9A-Z]+|ASIA(?=[0-9A-Z]*[0-9])[0-9A-Z]+|xox[baprs]-[A-Za-z0-9-]+|tok_[A-Za-z0-9_-]+)(?![A-Za-z0-9])"#,
        []
      ),
      (
        #"(?:(?<![A-Za-z0-9])(?:source_ui_[0-9a-f-]+|transfer_ui_[0-9a-f-]+(?:\.json)?|draft_[0-9a-f]{12,}(?:\.json)?|files_[0-9a-f]{12,}|NSCocoaErrorDomain|NSPOSIXErrorDomain|NSURLErrorDomain|NSFilePath)(?![A-Za-z0-9])|(?<![A-Za-z0-9])\.(?:foundation|download_[0-9a-f-]+))"#,
        [.caseInsensitive]
      ),
    ]
    return specs.compactMap { try? NSRegularExpression(pattern: $0.0, options: $0.1) }
  }()

  private static let encodedPathSeparatorRegex: NSRegularExpression? = try? NSRegularExpression(
    pattern: #"%(?:2[fF]|5[cC])"#,
    options: []
  )

  private static let diagnosticPathAndFileRegexes: [NSRegularExpression] = {
    let specs: [(String, NSRegularExpression.Options)] = [
      (#"(?:^|[\s"'“(])~"#, []),
      (#"%(?:2[fF]|5[cC])"#, []),
      (#"\b[A-Za-z]:(?=[\\/]|[A-Za-z])"#, []),
      (
        #"(?:"[^"]*"|“[^”]*”|`[^`]*`|(?<![A-Za-z0-9])‘[^’]*’|(?<![A-Za-z0-9])'[^']*'(?![A-Za-z0-9]))"#,
        []
      ),
      (#"(?:[A-Za-z0-9_-]\.[A-Za-z]{2,10}\b|(?:^|[\s([<{])\.[A-Za-z][A-Za-z0-9._-]*)"#, []),
      (
        #"(?:\$(?:HOME|TMPDIR)\b|%(?:USERPROFILE|APPDATA|LOCALAPPDATA)%|\b(?:CoreSimulator|Application Support|Group Containers|Mobile Documents)\b)"#,
        [.caseInsensitive]
      ),
    ]
    return specs.compactMap { try? NSRegularExpression(pattern: $0.0, options: $0.1) }
  }()

  private static func matchesRegex(_ regex: NSRegularExpression?, in text: String) -> Bool {
    guard let regex else { return false }
    let range = NSRange(text.startIndex..<text.endIndex, in: text)
    return regex.firstMatch(in: text, options: [], range: range) != nil
  }

  static func containsExplicitCredentialOrInternalIdentifier(in text: String) -> Bool {
    explicitCredentialAndIdentifierRegexes.contains { matchesRegex($0, in: text) }
  }

  private static func containsUnsafeDiagnosticContent(in flattened: String) -> Bool {
    if flattened.contains("\\") {
      return true
    }
    if flattened.contains("/") {
      var stripped = flattened
      if let allowedSlashTermsRegex {
        let range = NSRange(stripped.startIndex..<stripped.endIndex, in: stripped)
        stripped = allowedSlashTermsRegex.stringByReplacingMatches(
          in: stripped, options: [], range: range, withTemplate: " ")
      }
      if stripped.contains("/") {
        return true
      }
    }
    if containsExplicitCredentialOrInternalIdentifier(in: flattened) {
      return true
    }
    return diagnosticPathAndFileRegexes.contains { matchesRegex($0, in: flattened) }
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
    var omitDeclarationName: Bool? = nil
  }

  struct SeedFile: Codable, Sendable {
    var id: String
    var name: String
    var mediaType: String
    var contentUTF8: String
    var ownerID: String? = nil
    var teamReadable: Bool? = nil
  }

  var mode: String
  var failResumeCode: String?
  var failResumeMessage: String?
  var seedJournals: [SeedJournal]
  var seedFiles: [SeedFile]?

  init(
    mode: String = "manual",
    failResumeCode: String? = nil,
    failResumeMessage: String? = nil,
    seedJournals: [SeedJournal] = [],
    seedFiles: [SeedFile]? = nil
  ) {
    self.mode = mode
    self.failResumeCode = failResumeCode
    self.failResumeMessage = failResumeMessage
    self.seedJournals = seedJournals
    self.seedFiles = seedFiles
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
        let trimmedName = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeAttachmentName =
          trimmedName.isEmpty ? "file.bin" : String(trimmedName.prefix(240))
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
        var declarationFields: [String: JSONValue] = [
          "id": .string(resolvedFileID),
          "media_type": .string(item.mediaType),
          "size": .integer(size),
          "sha256": .string(sha),
        ]
        if item.omitDeclarationName != true {
          declarationFields["name"] = .string(safeAttachmentName)
        }
        initialFiles.append(fileObject)
        let journal = try makeJournal(
          id: item.id,
          binding: binding,
          settings: settings,
          direction: item.direction,
          declaration: .object(declarationFields),
          file: attachmentOnly,
          failure: item.failure
        )
        try await store.saveTransfer(journal)
      }
    }

    if let extraFiles = control.seedFiles {
      for (idx, item) in extraFiles.enumerated() {
        let bytes = Data(item.contentUTF8.utf8)
        let sha = FileAttachment.digest(bytes)
        let size = Int64(bytes.count)
        let suffix = Self.cacheSuffix(mediaType: item.mediaType)
        let cachedName = item.id + "_" + sha + suffix
        try writePrivateFile(bytes, to: transferDir.appendingPathComponent(cachedName))
        let timestamp = now - 240 - Int64(idx)
        let fileObject: JSONValue = .object([
          "id": .string(item.id),
          "name": .string(item.name),
          "media_type": .string(item.mediaType),
          "size": .integer(size),
          "sha256": .string(sha),
          "owner_id": .string(item.ownerID ?? PreviewIDs.mira),
          "state": .string("ready"),
          "team_readable": .bool(item.teamReadable ?? true),
          "revision": .integer(1),
          "created_at": .integer(timestamp),
          "finalized_at": .integer(timestamp),
          "published_at": .integer(timestamp),
        ])
        initialFiles.append(fileObject)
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
        let trimmedCode = control.failResumeCode?.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = (trimmedCode?.isEmpty == false) ? trimmedCode! : "unavailable"
        throw CLIFailure(code: code, message: failMessage)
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

    case .fileDelete:
      var current = loadFiles()
      guard let idx = current.firstIndex(where: { $0.id == mutation.target }),
        var obj = current[idx].object
      else {
        throw CLIFailure(code: "not-found", message: "Fixture file not found.")
      }
      let nextRevision = (obj["revision"]?.integer ?? 1) + 1
      obj["state"] = .string("deleted")
      obj["deleted_at"] = .integer(now)
      obj["revision"] = .integer(nextRevision)
      let deleted = JSONValue.object(obj)
      current[idx] = deleted
      try saveFiles(current)
      await publishSubscriptions()
      return CLIResponse(data: deleted, operationID: operationID, warnings: [])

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
