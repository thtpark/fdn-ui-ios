import Foundation
import FoundationCore
import Security

public struct MobileChatProviderConfig: Codable, Equatable, Sendable {
  public var providerID: String
  public var apiKey: String
  public var baseURL: String
  public var customModel: String
  public var discoveredModels: [String]

  public init(
    providerID: String, apiKey: String = "", baseURL: String = "", customModel: String = "",
    discoveredModels: [String] = []
  ) {
    self.providerID = providerID
    self.apiKey = apiKey
    self.baseURL = baseURL
    self.customModel = customModel
    self.discoveredModels = discoveredModels
  }

  private enum CodingKeys: String, CodingKey {
    case providerID, apiKey, baseURL, customModel, discoveredModels
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    providerID = try container.decode(String.self, forKey: .providerID)
    apiKey = try container.decodeIfPresent(String.self, forKey: .apiKey) ?? ""
    baseURL = try container.decodeIfPresent(String.self, forKey: .baseURL) ?? ""
    customModel = try container.decodeIfPresent(String.self, forKey: .customModel) ?? ""
    discoveredModels = try container.decodeIfPresent([String].self, forKey: .discoveredModels) ?? []
  }
}

public protocol MobileChatCredentialStoring: Sendable {
  func load(providerID: String) -> MobileChatProviderConfig?
  func save(_ config: MobileChatProviderConfig) throws
  func delete(providerID: String) throws
}

public final class KeychainMobileChatCredentialStore: MobileChatCredentialStoring,
  @unchecked Sendable
{
  private let service: String
  private let cacheLock = NSLock()
  private var cachedRecords: [String: MobileChatProviderConfig?] = [:]

  public init(service: String = "works.fdn.mobile.chat") {
    self.service = service
  }

  public func load(providerID: String) -> MobileChatProviderConfig? {
    if let hit = cacheLock.withLock({ cachedRecords[providerID] }) {
      return hit
    }
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: providerID,
      kSecReturnData as String: true,
      kSecReturnAttributes as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess else {
      cacheLock.withLock { cachedRecords[providerID] = .some(nil) }
      return nil
    }
    let data: Data?
    let accessible: String?
    if let dict = item as? [String: Any] {
      data = dict[kSecValueData as String] as? Data
      accessible = dict[kSecAttrAccessible as String] as? String
    } else {
      data = item as? Data
      accessible = nil
    }
    guard let data,
      let decoded = try? JSONDecoder().decode(MobileChatProviderConfig.self, from: data)
    else {
      cacheLock.withLock { cachedRecords[providerID] = .some(nil) }
      return nil
    }
    if let accessible,
      accessible != (kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    {
      try? save(decoded)
    } else {
      cacheLock.withLock { cachedRecords[providerID] = .some(decoded) }
    }
    return decoded
  }

  public func save(_ config: MobileChatProviderConfig) throws {
    let data = try JSONEncoder().encode(config)
    let deleteQuery: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: config.providerID,
    ]
    SecItemDelete(deleteQuery as CFDictionary)
    let addQuery: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: config.providerID,
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    let status = SecItemAdd(addQuery as CFDictionary, nil)
    guard status == errSecSuccess else {
      throw CLIFailure(
        code: "storage", message: "Could not save provider credential in Keychain (\(status)).")
    }
    cacheLock.withLock { cachedRecords[config.providerID] = .some(config) }
  }

  public func delete(providerID: String) throws {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: providerID,
    ]
    let status = SecItemDelete(query as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw CLIFailure(
        code: "storage", message: "Could not remove provider credential from Keychain (\(status)).")
    }
    cacheLock.withLock { cachedRecords[providerID] = .some(nil) }
  }
}

public actor InMemoryMobileChatCredentialStore: MobileChatCredentialStoring {
  private let lock = NSLock()
  nonisolated(unsafe) private var records: [String: MobileChatProviderConfig] = [:]

  public init(initial: [MobileChatProviderConfig] = []) {
    for item in initial { records[item.providerID] = item }
  }

  nonisolated public func load(providerID: String) -> MobileChatProviderConfig? {
    lock.withLock { records[providerID] }
  }

  nonisolated public func save(_ config: MobileChatProviderConfig) throws {
    lock.withLock { records[config.providerID] = config }
  }

  nonisolated public func delete(providerID: String) throws {
    _ = lock.withLock { records.removeValue(forKey: providerID) }
  }
}

public struct MobileChatModelClient: ChatModelClient {
  public static let supportedProviderIDs = ["openai", "anthropic", "gemini", "openai-compatible"]

  public let credentialStore: any MobileChatCredentialStoring
  private let urlSession: URLSession

  private static let defaultURLSession: URLSession = {
    let config = URLSessionConfiguration.default
    config.waitsForConnectivity = true
    config.shouldUseExtendedBackgroundIdleMode = true
    config.networkServiceType = .responsiveData
    config.timeoutIntervalForResource = 300
    return URLSession(configuration: config)
  }()

  public init(
    credentialStore: any MobileChatCredentialStoring = KeychainMobileChatCredentialStore(),
    urlSession: URLSession? = nil
  ) {
    self.credentialStore = credentialStore
    self.urlSession = urlSession ?? Self.defaultURLSession
  }

  public static func defaultModels(for providerID: String) -> [String] {
    switch providerID {
    case "openai":
      return ["gpt-4.1", "gpt-4o", "o4-mini", "gpt-4.1-mini"]
    case "anthropic":
      return ["claude-sonnet-4-20250514", "claude-3-7-sonnet-latest", "claude-3-5-haiku-latest"]
    case "gemini":
      return [
        "gemini-2.5-pro", "gemini-2.5-flash", "gemini-3.1-pro-preview", "gemini-3-flash-preview",
        "gemini-4-carbon", "gemini-4-neon", "gemini-4-argon", "gemini-4-hydrogen",
        "gemini-3.8-flash",
      ]
    case "openai-compatible":
      return ["gpt-4.1", "qwen3.8:27b-q8_0"]
    default:
      return []
    }
  }

  public static func defaultBaseURL(for providerID: String) -> String {
    switch providerID {
    case "openai": return "https://api.openai.com/v1/chat/completions"
    case "anthropic": return "https://api.anthropic.com/v1/messages"
    case "gemini": return "https://generativelanguage.googleapis.com/v1beta"
    case "openai-compatible": return "https://models.inference.ai.azure.com/chat/completions"
    default: return ""
    }
  }

  public func discoverProviders(cli: any AgentCLI, settings: ConnectionSettings) async
    -> [ChatProviderOption]
  {
    Self.supportedProviderIDs.map { id in
      let saved = credentialStore.load(providerID: id)
      let hasKey = !(saved?.apiKey.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
      var models = (saved?.discoveredModels ?? []).filter {
        $0.range(of: "^[a-zA-Z0-9][a-zA-Z0-9._:/+-]{0,255}$", options: .regularExpression) != nil
      }
      for fallback in Self.defaultModels(for: id) where !models.contains(fallback) {
        models.append(fallback)
      }
      if let custom = saved?.customModel.trimmingCharacters(in: .whitespacesAndNewlines),
        !custom.isEmpty,
        custom.range(of: "^[a-zA-Z0-9][a-zA-Z0-9._:/+-]{0,255}$", options: .regularExpression)
          != nil,
        !models.contains(custom)
      {
        models.insert(custom, at: 0)
      }
      let endpoint =
        (saved?.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
          $0.isEmpty ? nil : $0
        } ?? Self.defaultBaseURL(for: id)
      return ChatProviderOption(
        id: id,
        version: "https",
        path: hasKey ? endpoint : "",
        authentication: hasKey ? "authenticated" : "login-required",
        models: hasKey ? models : [])
    }
  }

  public func verifyGeminiAndFetchModels(apiKey: String, baseURL: String = "") async throws
    -> [String]
  {
    let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !key.isEmpty, key.count <= 512,
      !key.unicodeScalars.contains(where: { $0.value <= 0x20 || $0.value >= 0x7f })
    else {
      throw CLIFailure.invalid("Gemini API key must be printable ASCII without whitespace.")
    }
    let rawBase =
      baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      ? Self.defaultBaseURL(for: "gemini")
      : baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanBase = rawBase.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    let url = try validatedEndpointURL("\(cleanBase)/models?pageSize=100")
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.timeoutInterval = 15
    request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
    let (data, response) = try await urlSession.data(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw CLIFailure(
        code: "transport", message: "Google Gemini API returned an invalid response.")
    }
    if http.statusCode == 400 || http.statusCode == 401 || http.statusCode == 403 {
      throw CLIFailure(
        code: "permission-denied",
        message: "Gemini API key was rejected by Google Gemini API; verify the key and try again.")
    }
    guard (200..<300).contains(http.statusCode), data.count <= 4 * 1024 * 1024 else {
      throw CLIFailure(
        code: "unavailable", message: "Google Gemini model check returned HTTP \(http.statusCode).")
    }
    let parsed = try JSONDecoder().decode(JSONValue.self, from: data)
    let entries = parsed["models"]?.array ?? []
    var discovered: [String] = []
    for entry in entries {
      let methods = (entry["supportedGenerationMethods"]?.array ?? []).compactMap(\.string)
      guard methods.isEmpty || methods.contains("generateContent") else { continue }
      guard var name = entry["name"]?.string, !name.isEmpty else { continue }
      if name.hasPrefix("models/") {
        name = String(name.dropFirst("models/".count))
      }
      if name.range(of: "^[a-zA-Z0-9][a-zA-Z0-9._:/+-]{0,255}$", options: .regularExpression)
        != nil,
        !discovered.contains(name)
      {
        discovered.append(name)
      }
    }
    return discovered
  }

  public func complete(
    prompt: String, provider: ChatProviderOption, model: String, timeout: Int = 180
  ) async throws -> String {
    guard let saved = credentialStore.load(providerID: provider.id) else {
      throw CLIFailure(
        code: "prerequisite",
        message: "Configure an API key for \(provider.displayName) in Provider settings first.")
    }
    let key = saved.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !key.isEmpty else {
      throw CLIFailure(
        code: "prerequisite",
        message: "Configure a valid API key for \(provider.displayName) in Provider settings.")
    }
    let chosenModel =
      !model.isEmpty
      ? model
      : (!saved.customModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ? saved.customModel.trimmingCharacters(in: .whitespacesAndNewlines)
        : (Self.defaultModels(for: provider.id).first ?? "gpt-4.1"))
    guard
      chosenModel.range(
        of: "^[a-zA-Z0-9][a-zA-Z0-9._:/+-]{0,255}$", options: .regularExpression) != nil
    else {
      throw CLIFailure.invalid("Choose a valid model identifier.")
    }

    let contextWindow = ChatModelContextWindow.resolve(providerID: provider.id, model: chosenModel)
    guard Data(prompt.utf8).count <= contextWindow.maxPromptBytes else {
      throw CLIFailure.invalid(
        "The chat prompt exceeded the \(contextWindow.maxPromptBytes / (1024 * 1024)) MiB context limit for \(provider.displayName)."
      )
    }

    let endpointString =
      saved.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      ? Self.defaultBaseURL(for: provider.id)
      : saved.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)

    let (systemInstruction, userMessage) = Self.splitSystemAndUserPrompt(prompt)

    switch provider.id {
    case "openai", "openai-compatible":
      let url = try validatedEndpointURL(endpointString)
      var request = URLRequest(url: url)
      request.httpMethod = "POST"
      request.timeoutInterval = TimeInterval(timeout)
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
      var messages: [JSONValue] = []
      if let sys = systemInstruction {
        messages.append(.object(["role": .string("system"), "content": .string(sys)]))
      }
      messages.append(.object(["role": .string("user"), "content": .string(userMessage)]))
      let body: JSONValue = .object([
        "model": .string(chosenModel),
        "messages": .array(messages),
        "response_format": .object(["type": .string("json_object")]),
      ])
      request.httpBody = try body.encoded()
      let data = try await send(request, providerName: provider.displayName)
      let parsed = try JSONDecoder().decode(JSONValue.self, from: data)
      let text =
        (parsed["choices"]?.array?.first?["message"]?["content"]?.string ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else {
        throw CLIFailure(
          code: "provider-failed", message: "\(provider.displayName) returned an empty reply.")
      }
      return text

    case "anthropic":
      let url = try validatedEndpointURL(endpointString)
      var request = URLRequest(url: url)
      request.httpMethod = "POST"
      request.timeoutInterval = TimeInterval(timeout)
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.setValue(key, forHTTPHeaderField: "x-api-key")
      request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
      var fields: [String: JSONValue] = [
        "model": .string(chosenModel),
        "max_tokens": .integer(Int64(contextWindow.maxOutputTokens)),
        "messages": .array([
          .object(["role": .string("user"), "content": .string(userMessage)])
        ]),
      ]
      if let sys = systemInstruction {
        fields["system"] = .array([
          .object([
            "type": .string("text"),
            "text": .string(sys),
            "cache_control": .object(["type": .string("ephemeral")]),
          ])
        ])
      }
      let body: JSONValue = .object(fields)
      request.httpBody = try body.encoded()
      let data = try await send(request, providerName: provider.displayName)
      let parsed = try JSONDecoder().decode(JSONValue.self, from: data)
      let blocks = parsed["content"]?.array ?? []
      let text = blocks.compactMap { $0["text"]?.string }.joined()
        .trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else {
        throw CLIFailure(
          code: "provider-failed", message: "Anthropic returned an empty reply.")
      }
      return text

    case "gemini":
      let base = endpointString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
      let encodedModel =
        chosenModel.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? chosenModel
      let url = try validatedEndpointURL("\(base)/models/\(encodedModel):generateContent")
      var request = URLRequest(url: url)
      request.httpMethod = "POST"
      request.timeoutInterval = TimeInterval(timeout)
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
      var bodyFields: [String: JSONValue] = [
        "contents": .array([
          .object([
            "role": .string("user"),
            "parts": .array([.object(["text": .string(userMessage)])]),
          ])
        ]),
        "generationConfig": .object([
          "responseMimeType": .string("application/json"),
          "maxOutputTokens": .integer(Int64(contextWindow.maxOutputTokens)),
        ]),
      ]
      if let sys = systemInstruction {
        bodyFields["systemInstruction"] = .object([
          "parts": .array([.object(["text": .string(sys)])])
        ])
      }
      let body: JSONValue = .object(bodyFields)
      request.httpBody = try body.encoded()
      let data = try await send(request, providerName: provider.displayName)
      let parsed = try JSONDecoder().decode(JSONValue.self, from: data)
      let parts = parsed["candidates"]?.array?.first?["content"]?["parts"]?.array ?? []
      let text = parts.compactMap { $0["text"]?.string }.joined()
        .trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else {
        throw CLIFailure(
          code: "provider-failed", message: "Google Gemini returned an empty reply.")
      }
      return text

    default:
      throw CLIFailure.invalid("Unsupported mobile chat provider '\(provider.id)'.")
    }
  }

  private static func splitSystemAndUserPrompt(_ fullPrompt: String) -> (String?, String) {
    let marker = "\nCURRENT_UI_CONTEXT_JSON\n"
    guard let range = fullPrompt.range(of: marker) else {
      return (nil, fullPrompt)
    }
    let systemPart = String(fullPrompt[..<range.lowerBound]).trimmingCharacters(
      in: .whitespacesAndNewlines)
    let userPart = "CURRENT_UI_CONTEXT_JSON\n" + String(fullPrompt[range.upperBound...])
    guard !systemPart.isEmpty, !userPart.isEmpty else {
      return (nil, fullPrompt)
    }
    return (systemPart, userPart)
  }

  private func validatedEndpointURL(_ raw: String) throws -> URL {
    guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(), let host = url.host
    else {
      throw CLIFailure.invalid("Provide a valid HTTPS provider URL.")
    }
    let isLoopback = host == "127.0.0.1" || host == "localhost"
    guard scheme == "https" || (scheme == "http" && isLoopback) else {
      throw CLIFailure.invalid("Provider endpoint must use HTTPS.")
    }
    return url
  }

  private func send(_ request: URLRequest, providerName: String) async throws -> Data {
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await urlSession.data(for: request)
    } catch {
      try Task.checkCancellation()
      if Self.isTransientBackgroundSocketInterruption(error) {
        try await Task.sleep(for: .milliseconds(400))
        try Task.checkCancellation()
        (data, response) = try await urlSession.data(for: request)
      } else {
        throw error
      }
    }
    guard data.count <= 16 * 1024 * 1024 else {
      throw CLIFailure(
        code: "provider-failed", message: "\(providerName) response exceeded 16 MiB.")
    }
    guard let http = response as? HTTPURLResponse else {
      throw CLIFailure(code: "transport", message: "\(providerName) returned an invalid response.")
    }
    guard (200..<300).contains(http.statusCode) else {
      throw CLIFailure(
        code: "provider-failed",
        message: "\(providerName) HTTP \(http.statusCode) error during chat completion.")
    }
    return data
  }

  private static func isTransientBackgroundSocketInterruption(_ error: any Error) -> Bool {
    if let urlError = error as? URLError {
      switch urlError.code {
      case .networkConnectionLost, .notConnectedToInternet, .timedOut,
        .cannotConnectToHost, .dnsLookupFailed:
        return true
      default:
        break
      }
    }
    let nsError = error as NSError
    if nsError.domain == NSPOSIXErrorDomain && [53, 54, 57, 60].contains(nsError.code) {
      return true
    }
    return false
  }
}
