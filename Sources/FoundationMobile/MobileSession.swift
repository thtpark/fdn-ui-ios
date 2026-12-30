import Darwin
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
  public let screenshots: Bool
  public let transferFixture: Bool
  public let screenshotPage: String?
  public let root: URL
  public let deviceIdiom: MobileDeviceIdiom
  public var deviceCopy: MobileDeviceCopy { MobileDeviceCopy(idiom: deviceIdiom) }
  let navigation: MobileNavigation
  public private(set) var foreground = false
  public private(set) var backgrounded = false
  public private(set) var busy = false
  public private(set) var runtimeStatus: JSONValue?
  public var setupError: String?
  public var publicRequest: Data?
  public var deviceName: String {
    didSet {
      guard !suppressDeviceNamePersistence else { return }
      persistCustomDeviceNameDraftIfNeeded(deviceName)
    }
  }
  @ObservationIgnored private var suppressDeviceNamePersistence = false
  @ObservationIgnored private var runtime: NativeRuntime?
  @ObservationIgnored private var creatingRuntime: Task<NativeRuntime, any Error>?
  @ObservationIgnored private var phaseGeneration = UUID()
  @ObservationIgnored private var desiredConnection = false
  @ObservationIgnored private var desiredForeground = false
  @ObservationIgnored private var suspensionTask: Task<Void, Never>?
  @ObservationIgnored private var connectionTask: Task<Void, Never>?
  @ObservationIgnored private var appliedScreenshotPage = false
  #if os(iOS)
    @ObservationIgnored private let backgroundKeepalive = MobileBackgroundKeepalive()
  #endif
  public let credentialStore: any MobileChatCredentialStoring
  @ObservationIgnored private let suppliedChatModelClient: (any ChatModelClient)?
  private let store: PrivateStore
  private let settings: ConnectionSettings
  private let fixtureSeedDirectory: URL?
  private var usesMockTransport: Bool { preview || screenshots || transferFixture }

  public init(
    preview: Bool = false,
    screenshots: Bool = false,
    transferFixture: Bool = false,
    screenshotPage: String? = nil,
    root: URL? = nil,
    client: (any AgentCLI)? = nil,
    credentialStore: (any MobileChatCredentialStoring)? = nil,
    chatModelClient: (any ChatModelClient)? = nil,
    deviceIdiom: MobileDeviceIdiom? = nil
  ) {
    let resolvedIdiom = deviceIdiom ?? MobileDeviceIdiom.current
    self.deviceIdiom = resolvedIdiom
    self.navigation = MobileNavigation(deviceIdiom: resolvedIdiom)
    self.preview = preview
    self.screenshots = screenshots
    self.transferFixture = transferFixture
    self.screenshotPage = screenshotPage
    if screenshots {
      if screenshotPage == "home" || screenshotPage == "tasks-focus" {
        UserDefaults.standard.set(TaskViewMode.focus.rawValue, forKey: "foundation.tasks.viewMode")
      } else if screenshotPage == "tasks-board" {
        UserDefaults.standard.set(TaskViewMode.board.rawValue, forKey: "foundation.tasks.viewMode")
      } else if screenshotPage == "tasks-list" {
        UserDefaults.standard.set(TaskViewMode.list.rawValue, forKey: "foundation.tasks.viewMode")
      } else if screenshotPage == "shared-files" {
        UserDefaults.standard.set(
          SharedFileViewMode.icons.rawValue, forKey: "foundation.mobile.files.viewMode")
      }
    }
    let mockMode = preview || screenshots || transferFixture
    let previewFixtureDirectory: URL? = {
      guard preview, !screenshots, root == nil,
        let raw = ProcessInfo.processInfo.environment["FDN_PREVIEW_FIXTURE_DIR"],
        !raw.isEmpty
      else { return nil }
      return URL(fileURLWithPath: raw, isDirectory: true).resolvingSymlinksInPath()
    }()
    let transferFixtureDirectory: URL? = {
      guard transferFixture, !preview, !screenshots, root == nil,
        let raw = ProcessInfo.processInfo.environment["FDN_TRANSFER_FIXTURE_DIR"],
        !raw.isEmpty
      else { return nil }
      return URL(fileURLWithPath: raw, isDirectory: true).resolvingSymlinksInPath()
    }()
    self.fixtureSeedDirectory = transferFixtureDirectory ?? previewFixtureDirectory
    let simulatorSetupDirectory: URL? = {
      #if targetEnvironment(simulator)
        guard !mockMode, root == nil,
          let raw = ProcessInfo.processInfo.environment["FDN_SIMULATOR_SETUP_DIR"],
          !raw.isEmpty
        else { return nil }
        return URL(fileURLWithPath: raw, isDirectory: true).resolvingSymlinksInPath()
      #else
        return nil
      #endif
    }()
    let location =
      root
      ?? transferFixtureDirectory?.appendingPathComponent("AppRoot", isDirectory: true)
      ?? previewFixtureDirectory?.appendingPathComponent("AppRoot", isDirectory: true)
      ?? simulatorSetupDirectory?.appendingPathComponent("AppRoot", isDirectory: true)
      ?? (mockMode
        ? FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
          .appendingPathComponent(
            "FoundationPhone\(screenshots ? "Screenshots" : "Preview")-\(UUID().uuidString)")
        : PrivateStore.defaultRoot)
    self.root = location
    self.deviceName =
      Self.restoredDeviceName(in: location)
      ?? MobileDeviceCopy(idiom: resolvedIdiom).defaultDeviceName
    let resolvedCredentials: any MobileChatCredentialStoring
    if let credentialStore {
      resolvedCredentials = credentialStore
    } else if screenshots {
      resolvedCredentials = InMemoryMobileChatCredentialStore(
        initial: AppStoreDemoData.credentialConfigs)
    } else if preview || transferFixture {
      resolvedCredentials = InMemoryMobileChatCredentialStore()
    } else {
      resolvedCredentials = KeychainMobileChatCredentialStore()
    }
    self.credentialStore = resolvedCredentials
    self.suppliedChatModelClient = chatModelClient
    settings = ConnectionSettings(
      executable: "/embedded/FoundationRuntime",
      configuration: location.appendingPathComponent("Runtime/config.json").path)
    store = PrivateStore(root: location.appendingPathComponent("Drafts", isDirectory: true))
    let resolvedClient: (any AgentCLI)? =
      client
      ?? (screenshots
        ? AppStoreDemoCLI()
        : transferFixtureDirectory.map { TransferRecoveryFixtureCLI(directory: $0) }
          ?? previewFixtureDirectory.map { PreviewFixtureNoteCLI(directory: $0) })
    let resolvedChatClient: (any ChatModelClient)?
    if let chatModelClient {
      resolvedChatClient = chatModelClient
    } else if screenshots {
      resolvedChatClient = AppStoreDemoChatModelClient()
    } else if preview || transferFixture {
      resolvedChatClient = nil
    } else {
      resolvedChatClient = MobileChatModelClient(credentialStore: resolvedCredentials)
    }
    let initialModel = AppModel(
      preview: preview, settings: settings, privateStore: store, client: resolvedClient,
      chatModelClient: resolvedChatClient)
    model = initialModel
    bindChatNavigation(to: initialModel)
    if screenshots {
      navigation.taskFilters.mine = false
    }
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
      if !usesMockTransport, let runtime {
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
    } else if usesMockTransport || desiredConnection {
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
      if usesMockTransport {
        if screenshots && !appliedScreenshotPage {
          try await AppStoreDemoData.seedStore(
            store, settings: settings, now: Int64(Date().timeIntervalSince1970))
        }
        if let fixtureSeedDirectory {
          try await TransferRecoveryFixtureCLI.seedStoreIfNeeded(
            store: store, settings: settings, directory: fixtureSeedDirectory)
        }
        model.setVisible(true)
        model.sceneForeground = foreground
        await model.connect()
        if screenshots && !appliedScreenshotPage {
          appliedScreenshotPage = true
          await model.load(ReadQuery(.tasks))
          await model.load(ReadQuery(.rooms))
          await model.load(ReadQuery(.discussion, id: AppStoreDemoIDs.mtlsTask))
          await model.load(ReadQuery(.run, id: AppStoreDemoIDs.mtlsRun))
          await model.refreshChatProviders()
          applyInitialScreenshotPageIfNeeded()
        }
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
        syncEnrolledOrPreparedDeviceName(from: runtimeStatus)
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
    guard !busy, !usesMockTransport else { return }
    busy = true
    setupError = nil
    defer { busy = false }
    do {
      let native = try await native()
      guard foreground else { throw CancellationError() }
      let request = try await native.prepare(name: deviceName)
      publicRequest = try request.encoded()
      if let preparedName = request["name"]?.string,
        !preparedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      {
        setDeviceNameWithoutDraftPersistence(preparedName)
        removeCustomDeviceNameDraft()
      }
      runtimeStatus = try await native.status()
    } catch { setupError = error.localizedDescription }
  }

  public func prepareOffline() async {
    guard !usesMockTransport else { return }
    do { _ = try await native() } catch { setupError = error.localizedDescription }
  }

  public func importProfile(_ data: Data) async {
    guard !busy, !usesMockTransport else { return }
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
      syncEnrolledOrPreparedDeviceName(from: runtimeStatus)
    } catch { setupError = error.localizedDescription }
  }

  public func applyScreenshotPage(_ page: String) {
    navigation.showingAccount = false
    switch page {
    case "home", "tasks-focus":
      UserDefaults.standard.set(TaskViewMode.focus.rawValue, forKey: "foundation.tasks.viewMode")
      navigation.tab = .tasks
      navigation.paths[.tasks] = []
    case "chat":
      model.selectedChatID = AppStoreDemoIDs.mainChatID
      model.selectedChatProvider = "gemini"
      model.selectedChatModel = "gemini-2.5-pro"
      navigation.tab = .messages
      navigation.paths[.messages] = [.aiAssistant]
    case "chat-confirm":
      model.selectedChatID = AppStoreDemoIDs.confirmChatID
      model.selectedChatProvider = "gemini"
      model.selectedChatModel = "gemini-2.5-pro"
      navigation.tab = .messages
      navigation.paths[.messages] = [.aiAssistant]
      Task {
        await model.sendChatPrompt("Reset Kestrel runtime before switching to bf16")
      }
    case "tasks-list":
      UserDefaults.standard.set(TaskViewMode.list.rawValue, forKey: "foundation.tasks.viewMode")
      navigation.taskFilters.mine = false
      navigation.tab = .tasks
      navigation.paths[.tasks] = []
    case "tasks-board":
      UserDefaults.standard.set(TaskViewMode.board.rawValue, forKey: "foundation.tasks.viewMode")
      navigation.taskFilters.mine = false
      navigation.tab = .tasks
      navigation.paths[.tasks] = []
    case "task-detail":
      navigation.taskFilters.mine = false
      let listQuery = navigation.taskQuery(actorID: model.actor?.id)
      navigation.taskSections[AppStoreDemoIDs.mtlsTask] = .activity
      navigation.tab = .tasks
      navigation.paths[.tasks] = [.task(AppStoreDemoIDs.mtlsTask, list: listQuery)]
    case "messages":
      model.roomFilter = "all"
      navigation.tab = .messages
      navigation.paths[.messages] = []
    case "room-conversation":
      navigation.tab = .messages
      navigation.paths[.messages] = [.room(AppStoreDemoIDs.atlasRoom)]
    case "agents":
      navigation.tab = .agents
      navigation.paths[.agents] = []
    case "agent-detail":
      navigation.tab = .agents
      navigation.paths[.agents] = [.agent(AppStoreDemoIDs.atlas)]
    case "agent-diagnostics":
      navigation.tab = .agents
      navigation.paths[.agents] = [
        .agent(AppStoreDemoIDs.atlas),
        .agentDiagnostics(AppStoreDemoIDs.atlas),
      ]
    case "credit-usage":
      model.selectedUsageAgentID = ""
      navigation.tab = .library
      navigation.paths[.library] = [.usage]
    case "shared-notes":
      navigation.noteScope = "company"
      navigation.tab = .library
      navigation.paths[.library] = [.notes]
    case "shared-files":
      UserDefaults.standard.set(
        SharedFileViewMode.icons.rawValue, forKey: "foundation.mobile.files.viewMode")
      navigation.tab = .library
      navigation.paths[.library] = [.files]
    case "publications":
      navigation.tab = .library
      navigation.paths[.library] = [.publications]
    case "more", "library":
      navigation.tab = .library
      navigation.paths[.library] = []
    case "account":
      UserDefaults.standard.set(TaskViewMode.focus.rawValue, forKey: "foundation.tasks.viewMode")
      navigation.tab = .tasks
      navigation.paths[.tasks] = []
      navigation.showingAccount = true
    default:
      break
    }
  }

  private func applyInitialScreenshotPageIfNeeded() {
    guard let page = screenshotPage, !page.isEmpty else { return }
    applyScreenshotPage(page)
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

  private static let setupDeviceNameDraftFilename = "setup_device_name.json"

  private struct StoredConnectionProfileName: Decodable {
    struct Identity: Decodable {
      let deviceName: String?

      enum CodingKeys: String, CodingKey {
        case deviceName = "device_name"
      }
    }
    let identity: Identity?
  }

  private struct StoredPublicRequestName: Decodable {
    let name: String?
  }

  private struct StoredDeviceBundleName: Decodable {
    struct Public: Decodable {
      let name: String?
    }
    let `public`: Public?
  }

  private struct StoredDeviceNameDraft: Codable {
    let deviceName: String

    enum CodingKeys: String, CodingKey {
      case deviceName = "device_name"
    }
  }

  private static func nonEmptyIdentityName(_ candidate: String?) -> String? {
    guard let candidate,
      !candidate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return nil }
    return candidate
  }

  private static func readBoundedOwnerFile(_ url: URL, maxBytes: Int = 1_048_576) -> Data? {
    let fd = open(url.path, O_RDONLY | O_NOFOLLOW)
    guard fd >= 0 else { return nil }
    defer { _ = Darwin.close(fd) }
    var info = stat()
    guard fstat(fd, &info) == 0,
      (info.st_mode & S_IFMT) == S_IFREG,
      info.st_uid == geteuid(),
      (info.st_mode & 0o077) == 0,
      info.st_size >= 0,
      info.st_size <= Int64(maxBytes)
    else { return nil }
    let count = Int(info.st_size)
    if count == 0 { return Data() }
    var buffer = Data(count: count)
    let readAll = buffer.withUnsafeMutableBytes { raw -> Bool in
      guard let base = raw.baseAddress else { return false }
      var offset = 0
      while offset < count {
        let got = Darwin.read(fd, base.advanced(by: offset), count - offset)
        if got < 0 {
          if errno == EINTR { continue }
          return false
        }
        if got == 0 { break }
        offset += got
      }
      return offset == count
    }
    return readAll ? buffer : nil
  }

  static func enrolledOrPreparedDeviceName(in root: URL) -> String? {
    let runtimeDir = root.appendingPathComponent("Runtime", isDirectory: true)
    let connectionURL =
      runtimeDir
      .appendingPathComponent("identity", isDirectory: true)
      .appendingPathComponent("connection.json", isDirectory: false)
    if let data = readBoundedOwnerFile(connectionURL),
      let decoded = try? JSONDecoder().decode(StoredConnectionProfileName.self, from: data),
      let name = nonEmptyIdentityName(decoded.identity?.deviceName)
    {
      return name
    }
    let requestURL =
      runtimeDir
      .appendingPathComponent("exchange", isDirectory: true)
      .appendingPathComponent("public-request.json", isDirectory: false)
    if let data = readBoundedOwnerFile(requestURL),
      let decoded = try? JSONDecoder().decode(StoredPublicRequestName.self, from: data),
      let name = nonEmptyIdentityName(decoded.name)
    {
      return name
    }
    let deviceURL =
      runtimeDir
      .appendingPathComponent("identity", isDirectory: true)
      .appendingPathComponent("device.json", isDirectory: false)
    if let data = readBoundedOwnerFile(deviceURL),
      let decoded = try? JSONDecoder().decode(StoredDeviceBundleName.self, from: data),
      let name = nonEmptyIdentityName(decoded.public?.name)
    {
      return name
    }
    return nil
  }

  static func customDeviceNameDraft(in root: URL) -> String? {
    let draftURL = root.appendingPathComponent(setupDeviceNameDraftFilename, isDirectory: false)
    guard let data = readBoundedOwnerFile(draftURL, maxBytes: 4096),
      let decoded = try? JSONDecoder().decode(StoredDeviceNameDraft.self, from: data)
    else { return nil }
    return nonEmptyIdentityName(decoded.deviceName)
  }

  static func restoredDeviceName(in root: URL) -> String? {
    enrolledOrPreparedDeviceName(in: root) ?? customDeviceNameDraft(in: root)
  }

  private func setDeviceNameWithoutDraftPersistence(_ value: String) {
    guard deviceName != value else { return }
    suppressDeviceNamePersistence = true
    defer { suppressDeviceNamePersistence = false }
    deviceName = value
  }

  private func syncEnrolledOrPreparedDeviceName(from status: JSONValue?) {
    if let statusName = Self.nonEmptyIdentityName(status?["identity"]?["device_name"]?.string) {
      setDeviceNameWithoutDraftPersistence(statusName)
      removeCustomDeviceNameDraft()
    } else if let storedName = Self.enrolledOrPreparedDeviceName(in: root) {
      setDeviceNameWithoutDraftPersistence(storedName)
      removeCustomDeviceNameDraft()
    }
  }

  private func removeCustomDeviceNameDraft() {
    let draftURL = root.appendingPathComponent(
      Self.setupDeviceNameDraftFilename, isDirectory: false)
    _ = Darwin.unlink(draftURL.path)
  }

  private func persistCustomDeviceNameDraftIfNeeded(_ value: String) {
    guard Self.enrolledOrPreparedDeviceName(in: root) == nil else { return }
    guard let nonEmpty = Self.nonEmptyIdentityName(value) else {
      removeCustomDeviceNameDraft()
      return
    }
    do {
      try FileManager.default.createDirectory(
        at: root, withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
      var rootStat = stat()
      guard lstat(root.path, &rootStat) == 0,
        (rootStat.st_mode & S_IFMT) == S_IFDIR,
        rootStat.st_uid == geteuid()
      else { return }
      if (rootStat.st_mode & 0o077) != 0 {
        guard chmod(root.path, 0o700) == 0 else { return }
      }
      let payload = try JSONEncoder().encode(StoredDeviceNameDraft(deviceName: nonEmpty))
      let tempURL = root.appendingPathComponent(
        ".\(Self.setupDeviceNameDraftFilename).\(UUID().uuidString)", isDirectory: false)
      let fd = open(tempURL.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
      guard fd >= 0 else { return }
      var wroteAll = false
      payload.withUnsafeBytes { raw in
        guard let base = raw.baseAddress else { return }
        var offset = 0
        while offset < payload.count {
          let written = Darwin.write(fd, base.advanced(by: offset), payload.count - offset)
          if written < 0 {
            if errno == EINTR { continue }
            return
          }
          offset += written
        }
        wroteAll = (offset == payload.count)
      }
      _ = Darwin.close(fd)
      guard wroteAll else {
        _ = Darwin.unlink(tempURL.path)
        return
      }
      let finalURL = root.appendingPathComponent(
        Self.setupDeviceNameDraftFilename, isDirectory: false)
      if Darwin.rename(tempURL.path, finalURL.path) != 0 {
        _ = Darwin.unlink(tempURL.path)
      }
    } catch {
      return
    }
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
