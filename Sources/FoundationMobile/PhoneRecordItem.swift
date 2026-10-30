import FoundationCore

struct PhoneRecordItem: Identifiable {
  let id: String
  let value: JSONValue

  static func identify(_ values: [JSONValue], kind: ReadQuery.Kind) throws -> [PhoneRecordItem] {
    var seen = Set<String>()
    return try values.map { value in
      let key: String?
      switch kind {
      case .guides: key = value["path"]?.string
      case .events, .taskHistory, .noteHistory:
        key = value["sequence"]?.integer.map { String($0) }
      case .knowledgeHistory:
        key = value["revision"]?.integer.map { "\(value.id ?? ""):\($0)" }
      case .devices: key = value["device_id"]?.string ?? value.id
      default: key = value.id
      }
      guard let key, !key.isEmpty else {
        throw CLIFailure.protocolError(
          "The CLI record has no stable identity for \(kind.rawValue).")
      }
      let id = kind.rawValue + ":" + key
      guard seen.insert(id).inserted else {
        throw CLIFailure.protocolError(
          "The CLI returned duplicate \(kind.rawValue) record identities.")
      }
      return PhoneRecordItem(id: id, value: value)
    }
  }
}
