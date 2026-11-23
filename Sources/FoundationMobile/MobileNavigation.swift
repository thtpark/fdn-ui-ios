import FoundationCore
import Observation

enum MobileTab: String, CaseIterable, Identifiable {
  case home = "Home"
  case chat = "Chat"
  case tasks = "Tasks"
  case inbox = "Inbox"
  case more = "More"
  var id: String { rawValue }
  var symbol: String {
    switch self {
    case .home: "square.grid.2x2"
    case .chat: "sparkles"
    case .tasks: "checklist"
    case .inbox: "tray"
    case .more: "ellipsis.circle"
    }
  }
}

enum MobileDestination: Hashable {
  case task(String, list: ReadQuery)
  case conversation(String, list: ReadQuery)
  case records(ReadQuery, title: String)
  case agent(String)
  case diagnostics
  case agentDiagnostics(String)
  case project(String)
  case notes
  case connection, proposals, help
  case guide(String)
  case capabilities
  case files, publications
  case reference(EntityReference)
}

enum MobileTaskSection: String, CaseIterable {
  case overview = "Overview"
  case activity = "Activity"
  case comments = "Comments"
  case worklogs = "Worklogs"
  case runs = "Runs & result"
  case history = "History"
  case technical = "Technical"

  var activityFilter: TaskActivityFilter {
    switch self {
    case .comments: .comments
    case .worklogs: .worklogs
    case .runs: .runs
    default: .all
    }
  }

  init(filter: TaskActivityFilter) {
    switch filter {
    case .all: self = .activity
    case .comments: self = .comments
    case .worklogs: self = .worklogs
    case .runs: self = .runs
    }
  }

  func queries(taskID: String) -> [ReadQuery] {
    activityFilter.queries(taskID: taskID)
      + (self == .history ? [ReadQuery(.taskHistory, id: taskID)] : [])
  }
}

struct MobileScreen: Equatable {
  let section: WorkspaceSection
  let queries: [ReadQuery]
}

@MainActor @Observable
final class MobileNavigation {
  var tab = MobileTab.home
  var paths: [MobileTab: [MobileDestination]] = [:]
  var taskFilters = TaskFilters()
  var taskMine: Bool {
    get { taskFilters.mine }
    set { taskFilters.mine = newValue }
  }
  var taskSearch: String {
    get { taskFilters.search }
    set { taskFilters.search = newValue }
  }
  var taskStatus: String {
    get { taskFilters.status }
    set { taskFilters.status = newValue }
  }
  var taskSections: [String: MobileTaskSection] = [:]
  var noteScope = "company"
  var noteTargets: [String: String] = [:]
  var retainedMessageID = ""

  func openReference(_ reference: EntityReference) {
    let destination: MobileDestination
    switch reference.kind {
    case .task:
      destination = .task(reference.id, list: ReadQuery(.tasks, archived: true))
      taskSections[reference.id] = .overview
    case .agent: destination = .agent(reference.id)
    case .project: destination = .project(reference.id)
    default: destination = .reference(reference)
    }
    if paths[tab]?.last != destination { paths[tab, default: []].append(destination) }
  }

  func openAgentDiagnostics(_ id: String) {
    let destination = MobileDestination.agentDiagnostics(id)
    if paths[tab]?.last != destination { paths[tab, default: []].append(destination) }
  }

  func navigateFromChat(section: WorkspaceSection, model: AppModel) {
    switch section {
    case .overview:
      tab = .home
      paths[.home] = []
    case .chat:
      tab = .chat
      paths[.chat] = []
    case .tasks:
      tab = .tasks
      if let id = model.selectedTaskID, !id.isEmpty {
        paths[.tasks] = [.task(id, list: taskQuery(actorID: model.actor?.id))]
      } else {
        paths[.tasks] = []
      }
    case .inbox:
      tab = .inbox
      if let id = model.selectedMessageID, !id.isEmpty {
        paths[.inbox] = [.conversation(id, list: inboxQuery(model: model))]
      } else {
        paths[.inbox] = []
      }
    case .notes:
      noteScope = model.noteScope
      if model.noteScope != "company" {
        noteTargets[model.noteScope] = model.noteTarget
      }
      tab = .more
      paths[.more] = [.notes]
    case .agents:
      tab = .more
      if let id = model.selectedAgentID, !id.isEmpty {
        paths[.more] = [.records(ReadQuery(.agents), title: "Agents"), .agent(id)]
      } else {
        paths[.more] = [.records(ReadQuery(.agents), title: "Agents")]
      }
    case .projects:
      tab = .more
      if let id = model.selectedProjectID, !id.isEmpty {
        paths[.more] = [.records(ReadQuery(.projects), title: "Projects"), .project(id)]
      } else {
        paths[.more] = [.records(ReadQuery(.projects), title: "Projects")]
      }
    case .diagnostics:
      tab = .more
      if let id = model.selectedDiagnosticsAgentID, !id.isEmpty {
        paths[.more] = [.agentDiagnostics(id)]
      } else {
        paths[.more] = [.diagnostics]
      }
    case .files:
      tab = .more
      paths[.more] = [.files]
    case .publications:
      tab = .more
      paths[.more] = [.publications]
    case .activity:
      tab = .more
      paths[.more] = [.records(ReadQuery(.events), title: "Shared activity")]
    case .knowledge:
      tab = .more
      paths[.more] = [.records(ReadQuery(.knowledge), title: "Private to this iPhone")]
    case .devices:
      tab = .more
      paths[.more] = [.records(ReadQuery(.devices), title: "Founder devices")]
    case .sessions:
      tab = .more
      paths[.more] = [.records(ReadQuery(.sessions), title: "Session metadata")]
    case .help:
      tab = .more
      paths[.more] = [.help]
    case .connection:
      tab = .more
      paths[.more] = [.connection]
    case .reference:
      if let reference = model.selectedReference {
        openReference(reference)
      }
    case .workspaces, .providers:
      tab = .more
      paths[.more] = [.capabilities]
    }
  }

  subscript(path tab: MobileTab) -> [MobileDestination] {
    get { paths[tab] ?? [] }
    set { paths[tab] = newValue }
  }

  subscript(section taskID: String) -> MobileTaskSection {
    get { taskSections[taskID] ?? .overview }
    set { taskSections[taskID] = newValue }
  }

  subscript(noteTarget scope: String) -> String {
    get { noteTargets[scope] ?? "" }
    set { noteTargets[scope] = newValue }
  }

  func taskQuery(actorID: String?) -> ReadQuery {
    taskFilters.query(actorID: actorID)
  }

  func inboxQuery(model: AppModel) -> ReadQuery {
    model.inboxFolder == "pending"
      ? ReadQuery(.inbox, urgent: model.inboxUrgent)
      : ReadQuery(.messageHistory, folder: model.inboxFolder)
  }

  var noteQuery: ReadQuery? {
    let target = noteTargets[noteScope] ?? ""
    guard noteScope == "company" || !target.isEmpty else { return nil }
    return ReadQuery(.note, id: noteScope == "company" ? "" : target, scope: noteScope)
  }

  func screen(model: AppModel) -> MobileScreen {
    if let destination = paths[tab]?.last {
      switch destination {
      case .task(let id, let list):
        let extra = (taskSections[id] ?? .overview).queries(taskID: id)
        return MobileScreen(
          section: .tasks, queries: [list, ReadQuery(.task, id: id)] + extra)
      case .conversation(let id, let list):
        let selected =
          model.resource(ReadQuery(.message, id: id)).value
          ?? model.resource(list).items.first { $0.id == id }
        let root = selected.flatMap(MessageConversation.rootID) ?? id
        let queries = [
          list, ReadQuery(.message, id: id), ReadQuery(.message, id: root),
          ReadQuery(.threadPage, id: root),
        ]
        var seen = Set<ReadQuery>()
        return MobileScreen(section: .inbox, queries: queries.filter { seen.insert($0).inserted })
      case .records(let query, _): return MobileScreen(section: .diagnostics, queries: [query])
      case .agent(let id):
        return MobileScreen(
          section: .agents, queries: [ReadQuery(.agent, id: id), ReadQuery(.environment, id: id)])
      case .diagnostics, .agentDiagnostics:
        return MobileScreen(section: .diagnostics, queries: [])
      case .project(let id):
        return MobileScreen(section: .projects, queries: [ReadQuery(.project, id: id)])
      case .notes:
        return MobileScreen(section: .notes, queries: noteQuery.map { [$0] } ?? [])
      case .reference(let reference):
        return MobileScreen(section: .reference, queries: [reference.query])
      case .connection: return MobileScreen(section: .connection, queries: [])
      case .proposals: return MobileScreen(section: .diagnostics, queries: [])
      case .help, .guide: return MobileScreen(section: .help, queries: [])
      case .capabilities: return MobileScreen(section: .diagnostics, queries: [])
      case .files: return MobileScreen(section: .files, queries: [ReadQuery(.files)])
      case .publications:
        return MobileScreen(section: .publications, queries: [ReadQuery(.publications)])
      }
    }
    switch tab {
    case .home: return MobileScreen(section: .overview, queries: [])
    case .chat: return MobileScreen(section: .chat, queries: [])
    case .tasks:
      return MobileScreen(section: .tasks, queries: [taskQuery(actorID: model.actor?.id)])
    case .inbox: return MobileScreen(section: .inbox, queries: [inboxQuery(model: model)])
    case .more: return MobileScreen(section: .diagnostics, queries: [])
    }
  }
}
