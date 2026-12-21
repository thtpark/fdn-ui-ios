import Foundation
import FoundationCore
import FoundationRuntime
import os

public final class NativeRuntime: @unchecked Sendable {
  private let lock = NSLock()
  private var handle: UInt64?
  private static let log = Logger(subsystem: "dev.foundation.mobile", category: "runtime")

  public init(root: URL) throws {
    var bytes = Data(root.path.utf8)
    let pointer = bytes.withUnsafeMutableBytes { buffer in
      FDNMobileOpen(buffer.baseAddress?.assumingMemoryBound(to: CChar.self), Int64(buffer.count))
    }
    let output = try Self.receive(pointer)
    let response = try CLIResponse.decode(output)
    let value = try response.data.requiredInteger("handle")
    guard value > 0 else {
      throw CLIFailure.protocolError("The native runtime returned an invalid handle.")
    }
    handle = UInt64(value)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    var directory = root
    try directory.setResourceValues(values)
    #if os(iOS)
      try FileManager.default.setAttributes(
        [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
        ofItemAtPath: root.path)
    #endif
  }

  deinit {
    if let id = takeHandle() {
      Task.detached {
        do {
          _ = try CLIResponse.decode(Self.receive(FDNMobileClose(id)))
        } catch {
          Self.log.error("Owned runtime cleanup failed; no operation was retried.")
        }
      }
    }
  }

  private func currentHandle() throws -> UInt64 {
    try lock.withLock {
      guard let handle else { throw CLIFailure.invalid("The app-owned native runtime is closed.") }
      return handle
    }
  }

  private func takeHandle() -> UInt64? {
    lock.withLock {
      let value = handle
      handle = nil
      return value
    }
  }

  private static func receive(_ pointer: UnsafeMutablePointer<CChar>?) throws -> Data {
    guard let pointer else {
      throw CLIFailure(code: "transport", message: "The native runtime returned no response.")
    }
    defer { FDNMobileFree(pointer) }
    guard let text = String(validatingCString: pointer), text.utf8.count <= 16 * 1024 * 1024 else {
      throw CLIFailure.protocolError("The native runtime returned invalid or oversized UTF-8.")
    }
    return Data(text.utf8)
  }

  public func call(_ value: JSONValue) async throws -> CLIResponse {
    guard var request = value.object else {
      throw CLIFailure.invalid("A native call requires an object.")
    }
    let id = UUID().uuidString
    request["id"] = .string(id)
    let input = try JSONValue.object(request).encoded()
    guard input.count <= 1_048_576 else {
      throw CLIFailure.invalid("The native request exceeds 1 MiB.")
    }
    let handle = try currentHandle()
    return try await withTaskCancellationHandler {
      try Task.checkCancellation()
      return try await Task.detached(priority: .userInitiated) {
        try Task.checkCancellation()
        var ownedInput = input
        let pointer = ownedInput.withUnsafeMutableBytes { buffer in
          FDNMobileCall(
            handle, buffer.baseAddress?.assumingMemoryBound(to: CChar.self), Int64(buffer.count))
        }
        let output = try Self.receive(pointer)
        return try CLIResponse.decode(output)
      }.value
    } onCancel: {
      var cancellation = Data(id.utf8)
      cancellation.withUnsafeMutableBytes { buffer in
        FDNMobileCancel(
          handle, buffer.baseAddress?.assumingMemoryBound(to: CChar.self), Int64(buffer.count))
      }
    }
  }

  public func next() async throws -> JSONValue {
    let handle = try currentHandle()
    return try await Task.detached(priority: .utility) {
      let data = try Self.receive(FDNMobileNext(handle))
      return try JSONDecoder().decode(JSONValue.self, from: data)
    }.value
  }

  public func start() async throws {
    _ = try await call(.object(["op": .string("runtime.start")]))
  }
  public func stop() async throws {
    _ = try await call(.object(["op": .string("runtime.stop")]))
  }
  public func status() async throws -> JSONValue {
    try await call(.object(["op": .string("runtime.status")])).data
  }
  public func humanRead(_ human: UInt64) async throws -> Data? {
    let handle = try currentHandle()
    return try await Task.detached(priority: .userInitiated) {
      var buffer = Data(count: 64 * 1024)
      let count = buffer.withUnsafeMutableBytes { bytes in
        FDNMobileHumanRead(
          handle, human, bytes.baseAddress?.assumingMemoryBound(to: CChar.self), Int64(bytes.count))
      }
      guard count >= 0 else {
        throw CLIFailure(code: "transport", message: "The protected terminal stream disconnected.")
      }
      if count == 0 { return nil }
      buffer.count = Int(count)
      return buffer
    }.value
  }
  public func humanWrite(_ human: UInt64, data: Data) async throws {
    guard !data.isEmpty, data.count <= 64 * 1024 else {
      throw CLIFailure.invalid("Protected terminal input exceeds its bounded frame.")
    }
    let handle = try currentHandle()
    try await Task.detached(priority: .userInitiated) {
      var offset = 0
      while offset < data.count {
        var chunk = Data(data.dropFirst(offset))
        let count = chunk.withUnsafeMutableBytes { bytes in
          FDNMobileHumanWrite(
            handle, human, bytes.baseAddress?.assumingMemoryBound(to: CChar.self),
            Int64(bytes.count))
        }
        guard count > 0 else {
          throw CLIFailure(
            code: "transport", message: "The protected terminal input was not delivered.")
        }
        offset += Int(count)
      }
    }.value
  }
  public func humanURL(_ human: UInt64) async throws -> URL {
    let handle = try currentHandle()
    for _ in 0..<100 {
      try Task.checkCancellation()
      if let pointer = FDNMobileHumanURL(handle, human) {
        defer { FDNMobileFree(pointer) }
        if let string = String(validatingCString: pointer), !string.isEmpty,
          let url = URL(string: string), url.scheme == "http", url.host == "127.0.0.1",
          url.path == "/bootstrap", url.port != nil
        {
          return url
        }
      }
      try await Task.sleep(for: .milliseconds(100))
    }
    throw CLIFailure(
      code: "unavailable", message: "The protected screen viewer did not become ready.")
  }
  public func closeHuman(_ human: UInt64) throws {
    guard FDNMobileHumanClose(try currentHandle(), human) == 0 else {
      throw CLIFailure(code: "transport", message: "Protected session cleanup requires inspection.")
    }
  }
  public func prepare(name: String) async throws -> JSONValue {
    try await call(.object(["op": .string("runtime.prepare"), "name": .string(name)])).data
  }
  public func connect(profile: Data) async throws {
    let value = try JSONDecoder().decode(JSONValue.self, from: profile)
    _ = try await call(.object(["op": .string("runtime.connect"), "profile": value]))
  }
  public func close() async throws {
    guard let handle = takeHandle() else { return }
    _ = try await Task.detached(priority: .utility) {
      try CLIResponse.decode(Self.receive(FDNMobileClose(handle)))
    }.value
  }
}

public actor EmbeddedCLI: AgentCLI {
  public let runtime: NativeRuntime
  private var reader: Task<Void, Never>?
  private var continuation: AsyncThrowingStream<ObservationEvent, any Error>.Continuation?
  private var generation = UUID()
  private var streamID: String?

  public init(runtime: NativeRuntime) { self.runtime = runtime }

  public func query(_ query: ReadQuery) async throws -> CLIResponse {
    _ = try query.arguments()
    let response = try await runtime.call(
      .object([
        "op": .string("query"), "query": try json(query),
      ]))
    try query.validate(response.data)
    return response
  }

  public func runRead(arguments: [String]) async throws -> CLIResponse {
    guard let mapped = DirectCLICommand.equivalentReadQuery(arguments: arguments) else {
      throw CLIFailure(
        code: "prerequisite",
        message:
          "'\(arguments.joined(separator: " "))' is a desktop-only CLI read; use a mobile-supported Foundation query."
      )
    }
    return try await query(mapped)
  }

  public func mutate(_ mutation: Mutation, operationID: String) async throws -> CLIResponse {
    try mutation.validate()
    let response = try await runtime.call(
      .object([
        "op": .string("mutate"),
        "arguments": .array(try mutation.arguments().map(JSONValue.string)),
        "body": mutation.body, "operation_id": .string(operationID),
        "revision": .integer(mutation.revision ?? 0),
      ]))
    guard response.operationID == operationID else {
      throw CLIFailure.protocolError(
        "The native write response belongs to a different exact proposal.")
    }
    return response
  }

  public func observations() -> AsyncThrowingStream<ObservationEvent, any Error> {
    continuation?.finish()
    continuation = nil
    let token = generation
    return AsyncThrowingStream(bufferingPolicy: .bufferingOldest(32)) { continuation in
      self.continuation = continuation
      if self.reader == nil {
        self.streamID = nil
        self.reader = Task { [weak self] in
          guard let self else { return }
          await self.readFrames(token)
        }
      } else if self.streamID != nil {
        continuation.yield(.connection(true))
      }
    }
  }

  private func readFrames(_ token: UUID) async {
    defer {
      if generation == token { reader = nil }
    }
    do {
      while !Task.isCancelled {
        let frame = try await runtime.next()
        guard generation == token else { return }
        try consume(frame)
      }
    } catch {
      guard generation == token else { return }
      continuation?.finish(throwing: error)
      continuation = nil
    }
  }

  private func consume(_ frame: JSONValue) throws {
    guard frame["protocol"]?.integer == 1, let type = frame["type"]?.string else {
      throw CLIFailure.protocolError("Unsupported native observation protocol.")
    }
    let incomingStream = frame["stream"]?.string ?? ""
    if !incomingStream.isEmpty {
      let id = incomingStream
      if let streamID, streamID != id {
        throw CLIFailure.protocolError(
          "Native observation changed its binding without reconnecting.")
      }
      streamID = id
    }
    let failure = try frame["error"].map {
      try JSONDecoder().decode(CLIFailure.self, from: $0.encoded())
    }
    let event: ObservationEvent
    switch type {
    case "ready":
      event = .connection(true)
    case "connection":
      if let failure {
        if incomingStream.isEmpty { throw failure }
        try emit(.failure(nil, failure))
      }
      event = .connection(failure == nil)
    case "snapshot":
      guard let raw = frame["query"] else {
        throw CLIFailure.protocolError("Native snapshot has no query.")
      }
      let query = try ReadQuery(observed: raw)
      if let failure {
        event = .failure(query, failure)
      } else {
        guard let data = frame["data"] else {
          throw CLIFailure.protocolError("Native snapshot has no data.")
        }
        try query.validate(data)
        event = .snapshot(query, CLIResponse(data: data, operationID: nil, warnings: []))
      }
    default:
      throw CLIFailure.protocolError("Unknown native observation frame.")
    }
    try emit(event)
  }

  private func emit(_ event: ObservationEvent) throws {
    if case .dropped = continuation?.yield(event) {
      throw CLIFailure(
        code: "unavailable",
        message: "Native observation queue filled. Reconnect to revalidate snapshots.")
    }
  }

  public func setSubscriptions(_ queries: [ReadQuery]) async throws {
    let queries = Array(Set(queries.filter(\.subscribable)))
    guard queries.count <= 32 else {
      throw CLIFailure.invalid("At most 32 visible interests may be observed.")
    }
    _ = try await runtime.call(
      .object([
        "op": .string("subscribe"), "queries": .array(try queries.map(json)),
      ]))
  }

  public func close() async {
    generation = UUID()
    continuation?.finish()
    continuation = nil
    let ownedReader = reader
    reader = nil
    ownedReader?.cancel()
    do { try await runtime.stop() } catch {
      NativeRuntimeCleanup.report(error)
    }
    await ownedReader?.value
  }

  public func watch(since: String?) -> AsyncThrowingStream<JSONValue, any Error> {
    AsyncThrowingStream {
      $0.finish(
        throwing: CLIFailure(
          code: "prerequisite",
          message: "Use scoped foreground observation interests on this device."))
    }
  }

  private func json<T: Encodable>(_ value: T) throws -> JSONValue {
    try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(value))
  }
}

private enum NativeRuntimeCleanup {
  static let log = Logger(subsystem: "dev.foundation.mobile", category: "cleanup")
  static func report(_ error: any Error) {
    log.error("Foreground runtime stop failed; retained proposals must be reconciled explicitly.")
  }
}
