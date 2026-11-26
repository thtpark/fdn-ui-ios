import Foundation
import FoundationCore
import Observation

#if os(iOS)
  import AVFAudio
  import BackgroundTasks
  import UIKit
#endif

@MainActor @Observable
public final class MobileSession {
  public static let backgroundChatTaskIdentifier = "works.fdn.mobile.chat-processing"
  public static let backgroundRefreshTaskIdentifier = "works.fdn.mobile.refresh"

  public private(set) var model: AppModel
  public let preview: Bool
  public let root: URL
  let navigation = MobileNavigation()
  public private(set) var foreground = false
  public private(set) var backgrounded = false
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
  #if os(iOS)
    @ObservationIgnored private let backgroundKeepalive = MobileBackgroundKeepalive()
  #endif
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
      chatModelClient
      ?? (preview ? nil : MobileChatModelClient(credentialStore: resolvedCredentials))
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
    target.onBackgroundWorkChanged = { [weak self] active in
      guard let self else { return }
      #if os(iOS)
        self.backgroundKeepalive.update(
          backgrounded: self.backgrounded,
          connected: self.model.connected,
          hasActiveWork: active)
      #endif
    }
  }

  public static func registerBackgroundTasksIfNeeded() {
    #if os(iOS)
      MobileBackgroundKeepalive.registerBackgroundTasksIfNeeded()
    #endif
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
    backgrounded = false
    await suspensionTask?.value
    await connectionTask?.value
    guard desiredForeground else { return }
    if !foreground {
      foreground = true
      phaseGeneration = UUID()
    }
    model.sceneForeground = true
    #if os(iOS)
      backgroundKeepalive.update(
        backgrounded: false,
        connected: model.connected,
        hasActiveWork: model.hasActiveBackgroundWork)
    #endif
    if model.connected {
      if !preview, let runtime {
        let status = try? await runtime.status()
        let isReady =
          status?["ready"]?.boolean == true || status?["state"]?.string == "active"
        if let status { runtimeStatus = status }
        if !isReady && !model.hasActiveBackgroundWork {
          _ = await model.shutdown()
          await connect()
          return
        }
      }
      model.ensureObserving()
      await model.refreshCurrent()
    } else if preview || desiredConnection {
      await connect()
    }
  }

  public func enterInactive() {
    model.sceneForeground = false
    #if os(iOS)
      backgroundKeepalive.update(
        backgrounded: backgrounded,
        connected: model.connected,
        hasActiveWork: model.hasActiveBackgroundWork)
    #endif
  }

  public func enterBackground() async {
    desiredForeground = false
    foreground = false
    backgrounded = true
    model.sceneForeground = false
    #if os(iOS)
      backgroundKeepalive.update(
        backgrounded: true,
        connected: model.connected,
        hasActiveWork: model.hasActiveBackgroundWork)
    #endif
    _ = await model.flushDrafts()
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
        model.sceneForeground = foreground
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
        model.sceneForeground = foreground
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
    backgrounded = false
    model.sceneForeground = false
    #if os(iOS)
      backgroundKeepalive.stopAll()
    #endif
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

#if os(iOS)
  @MainActor
  final class MobileBackgroundKeepalive {
    nonisolated(unsafe) private static var registered = false
    private static let registerLock = NSLock()

    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    private var audioEngine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var keepingAudioAlive = false

    static func registerBackgroundTasksIfNeeded() {
      let shouldRegister = registerLock.withLock { () -> Bool in
        if registered { return false }
        guard
          let permitted = Bundle.main.object(
            forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String],
          !permitted.isEmpty
        else {
          return false
        }
        registered = true
        return true
      }
      guard shouldRegister else { return }

      _ = BGTaskScheduler.shared.register(
        forTaskWithIdentifier: MobileSession.backgroundChatTaskIdentifier,
        using: nil
      ) { task in
        task.expirationHandler = {
          task.setTaskCompleted(success: false)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) {
          task.setTaskCompleted(success: true)
        }
      }

      _ = BGTaskScheduler.shared.register(
        forTaskWithIdentifier: MobileSession.backgroundRefreshTaskIdentifier,
        using: nil
      ) { task in
        task.expirationHandler = {
          task.setTaskCompleted(success: false)
        }
        task.setTaskCompleted(success: true)
      }
    }

    func update(backgrounded: Bool, connected: Bool, hasActiveWork: Bool) {
      if hasActiveWork || (backgrounded && connected) {
        beginAssertionIfNeeded()
      } else {
        endAssertionIfNeeded()
      }

      if backgrounded && hasActiveWork {
        scheduleBackgroundProcessingIfPermitted()
        startSilentAudioKeepaliveIfNeeded()
      } else {
        stopSilentAudioKeepalive()
        if !backgrounded && !hasActiveWork {
          endAssertionIfNeeded()
        }
      }
    }

    func stopAll() {
      stopSilentAudioKeepalive()
      endAssertionIfNeeded()
    }

    private func beginAssertionIfNeeded() {
      guard backgroundTaskID == .invalid else { return }
      let app = UIApplication.shared
      var taskID: UIBackgroundTaskIdentifier = .invalid
      taskID = app.beginBackgroundTask(withName: "works.fdn.mobile.execution") { [weak self] in
        Task { @MainActor in
          guard let self else {
            if taskID != .invalid { app.endBackgroundTask(taskID) }
            return
          }
          if self.backgroundTaskID == taskID {
            app.endBackgroundTask(taskID)
            self.backgroundTaskID = .invalid
          } else if taskID != .invalid {
            app.endBackgroundTask(taskID)
          }
        }
      }
      backgroundTaskID = taskID
    }

    private func endAssertionIfNeeded() {
      guard backgroundTaskID != .invalid else { return }
      let id = backgroundTaskID
      backgroundTaskID = .invalid
      UIApplication.shared.endBackgroundTask(id)
    }

    private func scheduleBackgroundProcessingIfPermitted() {
      guard
        let permitted = Bundle.main.object(
          forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String],
        permitted.contains(MobileSession.backgroundChatTaskIdentifier)
      else { return }
      let request = BGProcessingTaskRequest(
        identifier: MobileSession.backgroundChatTaskIdentifier)
      request.requiresNetworkConnectivity = true
      request.requiresExternalPower = false
      try? BGTaskScheduler.shared.submit(request)
    }

    private func startSilentAudioKeepaliveIfNeeded() {
      guard !keepingAudioAlive else { return }
      do {
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try audioSession.setActive(true, options: [])

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 8_000, channels: 1),
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8_000)
        else { return }
        buffer.frameLength = 8_000
        if let channel = buffer.floatChannelData?[0] {
          channel.initialize(repeating: 0, count: 8_000)
        }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0
        try engine.start()
        player.scheduleBuffer(buffer, at: nil, options: .loops)
        player.play()
        audioEngine = engine
        playerNode = player
        keepingAudioAlive = true
      } catch {
        keepingAudioAlive = false
      }
    }

    private func stopSilentAudioKeepalive() {
      guard keepingAudioAlive || audioEngine != nil else { return }
      playerNode?.stop()
      audioEngine?.stop()
      playerNode = nil
      audioEngine = nil
      keepingAudioAlive = false
      try? AVAudioSession.sharedInstance().setActive(
        false, options: [.notifyOthersOnDeactivation])
    }
  }
#endif
