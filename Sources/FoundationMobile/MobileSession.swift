import Foundation
import FoundationCore
import Observation

@MainActor @Observable
public final class MobileSession {
  public private(set) var model: AppModel
  public let preview: Bool
  public let root: URL
  let navigation = MobileNavigation()
  public private(set) var foreground = false
  public private(set) var busy = false
  public private(set) var runtimeStatus: JSONValue?
  public var setupError: String?
  public var publicRequest: Data?
  public var deviceName = "Founder iPhone"
  @ObservationIgnored private var runtime: NativeRuntime?
  @ObservationIgnored private var creatingRuntime: Task<NativeRuntime, any Error>?
  @ObservationIgnored private var phaseGeneration = UUID()
  @ObservationIgnored private var desiredConnection = false
  @ObservationIgnored private var desiredForeground = false
  @ObservationIgnored private var suspensionTask: Task<Void, Never>?
  @ObservationIgnored private var connectionTask: Task<Void, Never>?
  public let credentialStore: any MobileChatCredentialStoring
  @ObservationIgnored private let suppliedChatModelClient: (any ChatModelClient)?
  private let store: PrivateStore
  private let settings: ConnectionSettings

  public init(
    preview: Bool = false,
    root: URL? = nil,
    client: (any AgentCLI)? = nil,
    credentialStore: (any MobileChatCredentialStoring)? = nil,
    chatModelClient: (any ChatModelClient)? = nil
  ) {
    self.preview = preview
    let location =
      root
      ?? (preview
        ? FileManager.default.temporaryDirectory.appendingPathComponent(
          "FoundationPhonePreview-\(UUID().uuidString)")
        : PrivateStore.defaultRoot)
    self.root = location
    let resolvedCredentials: any MobileChatCredentialStoring =
      credentialStore
      ?? (preview ? InMemoryMobileChatCredentialStore() : KeychainMobileChatCredentialStore())
    self.credentialStore = resolvedCredentials
    self.suppliedChatModelClient = chatModelClient
    settings = ConnectionSettings(
      executable: "/embedded/FoundationRuntime",
      configuration: location.appendingPathComponent("Runtime/config.json").path)
    store = PrivateStore(root: location.appendingPathComponent("Drafts", isDirectory: true))
    let resolvedChatClient: (any ChatModelClient)? =
      chatModelClient ?? (preview ? nil : MobileChatModelClient(credentialStore: resolvedCredentials))
    let initialModel = AppModel(
      preview: preview, settings: settings, privateStore: store, client: client,
      chatModelClient: resolvedChatClient)
    model = initialModel
    bindChatNavigation(to: initialModel)
  }

  private func bindChatNavigation(to target: AppModel) {
    target.onChatNavigate = { [weak self, weak target] section in
      guard let self, let target else { return }
      self.navigation.navigateFromChat(section: section, model: target)
    }
  }

  public var manualAvailable: Bool { foreground && model.manualAvailable }

  var errorNotice: String? {
    get {
      guard case .error(let message)? = model.feedback else { return nil }
      return message
    }
    set {
      if let newValue {
        model.notice = newValue
      } else if case .error? = model.feedback {
        model.notice = nil
      }
    }
  }

  var warningNotice: String? {
    guard case .warning(let message)? = model.feedback else { return nil }
    return message
  }

  func dismissWarning() {
    if case .warning? = model.feedback { model.notice = nil }
  }

  func humanRuntime() throws -> NativeRuntime {
    guard foreground, model.connected, let runtime else {
      throw CLIFailure.invalid("An active foreground connection is required for human assistance.")
    }
    return runtime
  }

  func show(_ screen: MobileScreen) async {
    guard foreground, model.connected else { return }
    model.section = screen.section
    model.activeQueries = screen.queries
    if screen.section == .overview {
      await model.refreshOverview()
    } else {
      for query in screen.queries {
        guard !Task.isCancelled, foreground, model.connected else { return }
        await model.load(query)
      }
    }
  }

  private func native() async throws -> NativeRuntime {
    if let runtime { return runtime }
    let path = root.appendingPathComponent("Runtime", isDirectory: true)
    let creation: Task<NativeRuntime, any Error>
    if let creatingRuntime {
      creation = creatingRuntime
    } else {
      creation = Task.detached(priority: .userInitiated) { try NativeRuntime(root: path) }
      creatingRuntime = creation
    }
    let runtime: NativeRuntime
    do { runtime = try await creation.value } catch {
      creatingRuntime = nil
      throw error
    }
    if let existing = self.runtime { return existing }
    creatingRuntime = nil
    self.runtime = runtime
    let liveChatClient: any ChatModelClient =
      suppliedChatModelClient ?? MobileChatModelClient(credentialStore: credentialStore)
    let nextModel = AppModel(
      settings: settings, privateStore: store, client: EmbeddedCLI(runtime: runtime),
      chatModelClient: liveChatClient)
    model = nextModel
    bindChatNavigation(to: nextModel)
    return runtime
  }

  public func activate() async {
    desiredForeground = true
    await suspensionTask?.value
    await connectionTask?.value
    guard desiredForeground else { return }
    if !foreground {
      foreground = true
      phaseGeneration = UUID()
    }
    if !model.connected, preview || desiredConnection { await connect() }
  }

  public func connect() async {
    guard foreground, !busy, suspensionTask == nil, !model.connected else { return }
    let token = phaseGeneration
    busy = true
    setupError = nil
    let task = Task { await connectForeground(token) }
    connectionTask = task
    await task.value
  }

  private func connectForeground(_ token: UUID) async {
    defer {
      busy = false
      connectionTask = nil
    }
    do {
      if preview {
        model.setVisible(true)
        await model.connect()
      } else {
        let native = try await native()
        guard foreground, phaseGeneration == token else { throw CancellationError() }
        guard await model.shutdown() else {
          throw CLIFailure(
            code: "storage", message: model.notice ?? "Retained draft could not be saved.")
        }
        await model.waitForDisconnect()
        guard foreground, phaseGeneration == token else { throw CancellationError() }
        try await native.start()
        guard foreground, phaseGeneration == token else {
          try await native.stop()
          throw CancellationError()
        }
        model.setVisible(true)
        await model.connect()
        guard model.connected, model.actor?.founder == true else {
          let reason = model.connectionError ?? "This is not an active Founder device."
          _ = await model.shutdown()
          throw CLIFailure(code: "permission-denied", message: reason)
        }
        runtimeStatus = try await native.status()
      }
      desiredConnection = model.connected
    } catch {
      setupError = error.localizedDescription
    }
  }

  public func suspend() async {
    desiredForeground = false
    foreground = false
    phaseGeneration = UUID()
    await stopForeground()
  }

  private func stopForeground() async {
    if let suspensionTask {
      await suspensionTask.value
      return
    }
    let task = Task {
      await finishSuspension()
      suspensionTask = nil
    }
    suspensionTask = task
    await task.value
  }

  private func finishSuspension() async {
    let saved = await model.shutdown()
    model.setVisible(false)
    await model.waitForDisconnect()
    if let runtime {
      do { try await runtime.stop() } catch { setupError = error.localizedDescription }
    }
    if !saved {
      setupError =
        model.notice ?? "Draft persistence failed before suspension. No write was retried."
    }
    if let runtime {
      do { runtimeStatus = try await runtime.status() } catch {
        setupError = error.localizedDescription
      }
    }
  }

  public func disconnect() async {
    desiredConnection = false
    foreground = false
    let token = UUID()
    phaseGeneration = token
    await stopForeground()
    if phaseGeneration == token { foreground = desiredForeground }
  }

  public func prepareIdentity() async {
    guard !busy, !preview else { return }
    busy = true
    setupError = nil
    defer { busy = false }
    do {
      let native = try await native()
      guard foreground else { throw CancellationError() }
      let request = try await native.prepare(name: deviceName)
      publicRequest = try request.encoded()
      runtimeStatus = try await native.status()
    } catch { setupError = error.localizedDescription }
  }

  public func prepareOffline() async {
    guard !preview else { return }
    do { _ = try await native() } catch { setupError = error.localizedDescription }
  }

  public func importProfile(_ data: Data) async {
    guard !busy, !preview else { return }
    busy = true
    setupError = nil
    defer { busy = false }
    do {
      guard data.count <= 1_048_576 else {
        throw CLIFailure.invalid("Approved profile exceeds 1 MiB.")
      }
      let native = try await native()
      guard foreground else { throw CancellationError() }
      try await native.connect(profile: data)
      runtimeStatus = try await native.status()
    } catch { setupError = error.localizedDescription }
  }

  public func close() async {
    desiredConnection = false
    await suspend()
    if let creation = creatingRuntime {
      do {
        let created = try await creation.value
        if runtime == nil { runtime = created }
      } catch { setupError = error.localizedDescription }
      creatingRuntime = nil
    }
    if let runtime {
      do { try await runtime.close() } catch { setupError = error.localizedDescription }
    }
    runtime = nil
  }
}
