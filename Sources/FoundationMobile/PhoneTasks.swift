#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI

  struct PhoneTasks: View {
    let session: MobileSession
    @AppStorage("foundation.tasks.viewMode") private var viewMode = TaskViewMode.focus.rawValue
    @State private var selectedBoardColumn: TaskBoardColumn = .awaitingVerification
    private var model: AppModel { session.model }

    private var resolvedMode: TaskViewMode {
      TaskViewMode(rawValue: viewMode) ?? .focus
    }
    private var listQuery: ReadQuery { session.navigation.taskQuery(actorID: model.actor?.id) }
    private var boardQuery: ReadQuery {
      session.navigation.taskFilters.boardQuery(actorID: model.actor?.id)
    }
    private var summaryQuery: ReadQuery {
      session.navigation.taskFilters.summaryQuery(
        actorID: model.actor?.id, includeAssignee: resolvedMode == .list)
    }
    private var awaitingQuery: ReadQuery {
      ReadQuery(
        .tasks, project: session.navigation.taskFilters.project, status: "completed",
        archived: session.navigation.taskFilters.archived)
    }
    private var assignedQuery: ReadQuery {
      ReadQuery(
        .tasks, project: session.navigation.taskFilters.project, assignee: model.actor?.id ?? "",
        archived: session.navigation.taskFilters.archived)
    }

    private var currentSummary: TaskSummaryRecord {
      if let raw = model.resource(summaryQuery).value {
        return TaskSummaryRecord(raw)
      }
      let fallback =
        resolvedMode == .board ? model.resource(boardQuery).items : model.resource(listQuery).items
      return TaskSummaryRecord.fromLoadedTasks(
        fallback, projectID: session.navigation.taskFilters.project,
        includeArchived: session.navigation.taskFilters.archived)
    }

    private var selectedProjectName: String {
      let project = session.navigation.taskFilters.project
      return project.isEmpty ? "All projects" : model.name(for: project)
    }

    var body: some View {
      @Bindable var navigation = session.navigation
      VStack(spacing: 0) {
        PhoneStatusCallout(session: session)
        VStack(alignment: .leading, spacing: 10) {
          HStack(spacing: 8) {
            Menu {
              Button {
                navigation.taskFilters.project = ""
              } label: {
                Label(
                  "All projects",
                  systemImage: navigation.taskFilters.project.isEmpty ? "checkmark" : "folder")
              }
              if !model.projects.isEmpty {
                Divider()
                ForEach(model.projects, id: \.id) { project in
                  let projectID = project.id ?? ""
                  Button {
                    navigation.taskFilters.project = projectID
                  } label: {
                    Label(
                      project["name"]?.string ?? projectID,
                      systemImage: navigation.taskFilters.project == projectID
                        ? "checkmark" : "folder")
                  }
                }
              }
              Divider()
              Button("Manage projects…", systemImage: "folder.badge.gearshape") {
                navigation.paths[.tasks, default: []].append(
                  .records(ReadQuery(.projects), title: "Projects"))
              }
              Button("New project…", systemImage: "folder.badge.plus") {
                model.editor = .init(.projectCreate)
              }
              .disabled(!session.manualAvailable)
            } label: {
              HStack(spacing: 4) {
                Image(systemName: "folder")
                Text(selectedProjectName).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2)
              }
              .font(.subheadline.weight(.medium))
              .padding(.horizontal, 10).padding(.vertical, 6)
              .background(Color.secondary.opacity(0.10), in: Capsule())
            }
            .accessibilityIdentifier("tasks-project-menu")

            Spacer()

            Text(
              currentSummary.isAuthoritative
                ? "\(currentSummary.total) total" : "\(currentSummary.total) loaded"
            )
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
          }

          Picker("Task view", selection: $viewMode) {
            Text(TaskViewMode.focus.rawValue).tag(TaskViewMode.focus.rawValue)
            Text(TaskViewMode.board.rawValue).tag(TaskViewMode.board.rawValue)
            Text(TaskViewMode.list.rawValue).tag(TaskViewMode.list.rawValue)
          }
          .pickerStyle(.segmented)
          .accessibilityIdentifier("task-view-mode")

          if resolvedMode == .list {
            TaskFilterToolbar(model: model, filters: $navigation.taskFilters)
          }
        }.padding(.horizontal, 16).padding(.vertical, 10).background(.bar)
        Divider()

        switch resolvedMode {
        case .focus:
          focusList
        case .board:
          boardOverview
        case .list:
          allTasksList
        }
      }
      .navigationTitle("Tasks").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItemGroup(placement: .primaryAction) {
          Button {
            model.editor = .init(.taskCreate)
          } label: {
            Label("Create task", systemImage: "plus")
          }.disabled(!session.manualAvailable).accessibilityIdentifier("task-create")
          PhoneAccountToolbarButton(session: session)
        }
      }
      .task(id: [
        resolvedMode.rawValue, navigation.taskFilters.project, navigation.taskFilters.assignee,
        navigation.taskFilters.status, String(navigation.taskFilters.archived),
      ]) {
        await refreshCurrentView()
      }
    }

    private func refreshCurrentView() async {
      await model.load(summaryQuery)
      switch resolvedMode {
      case .focus:
        await model.load(awaitingQuery)
        await model.load(assignedQuery)
        await model.load(ReadQuery(.mentions))
      case .board:
        await model.load(boardQuery)
      case .list:
        await model.load(listQuery)
      }
    }

    private var focusList: some View {
      let awaiting = model.resource(awaitingQuery).items
      let mentions = model.resource(ReadQuery(.mentions)).items
      let assigned = model.resource(assignedQuery).items.filter { task in
        let status = task["status"]?.string ?? ""
        return !["done", "cancelled", "wont-do", "completed"].contains(status)
      }
      return List {
        if !awaiting.isEmpty {
          Section("Awaiting verification") {
            ForEach(awaiting, id: \.id) { task in
              NavigationLink(value: MobileDestination.task(task.id ?? "", list: awaitingQuery)) {
                TaskIssueRow(
                  task: task, project: model.name(for: task["project_id"]?.string),
                  assignee: model.name(for: task["assignee_id"]?.string))
              }.accessibilityIdentifier("task-row-\(task.id ?? "")")
            }
          }
        }
        if !mentions.isEmpty {
          Section("Mentions") {
            ForEach(Array(mentions.enumerated()), id: \.offset) { _, mention in
              let entryID = mention["entry_id"]?.string ?? ""
              let taskID = mention["task_id"]?.string ?? ""
              VStack(alignment: .leading, spacing: 6) {
                if !taskID.isEmpty {
                  NavigationLink(value: MobileDestination.task(taskID, list: assignedQuery)) {
                    VStack(alignment: .leading, spacing: 3) {
                      Text(model.name(for: taskID)).font(.subheadline.weight(.semibold))
                      Text("Pending mention").font(.caption).foregroundStyle(.secondary)
                    }
                  }
                } else {
                  EntityLink(entryID, title: "Pending mention")
                }
                PhoneAction(
                  title: "Handle mention", symbol: "checkmark.bubble", session: session,
                  request: .init(.mention, target: entryID, basis: mention))
              }.padding(.vertical, 4)
            }
          }
        }
        if !assigned.isEmpty {
          Section("Assigned to me") {
            ForEach(assigned, id: \.id) { task in
              NavigationLink(value: MobileDestination.task(task.id ?? "", list: assignedQuery)) {
                TaskIssueRow(
                  task: task, project: model.name(for: task["project_id"]?.string),
                  assignee: model.name(for: task["assignee_id"]?.string))
              }.accessibilityIdentifier("task-row-\(task.id ?? "")")
            }
          }
        }
      }
      .listStyle(.insetGrouped)
      .overlay {
        if awaiting.isEmpty && mentions.isEmpty && assigned.isEmpty
          && model.resource(awaitingQuery).value != nil
          && model.resource(assignedQuery).value != nil
        {
          VStack(spacing: 12) {
            ContentUnavailableView(
              "Nothing in Focus", systemImage: "checkmark.circle",
              description: Text(
                "No results awaiting verification, pending mentions, or open assignments."))
            HStack(spacing: 12) {
              Button("Open Board") { viewMode = TaskViewMode.board.rawValue }
                .buttonStyle(.borderedProminent)
              Button("Browse List") {
                session.navigation.taskFilters.mine = false
                viewMode = TaskViewMode.list.rawValue
              }
              .buttonStyle(.bordered)
            }
          }
        }
      }
      .refreshable { await refreshCurrentView() }
      .accessibilityIdentifier("task-focus-list")
    }

    private var boardOverview: some View {
      let boardTasks = session.navigation.taskFilters.matching(model.resource(boardQuery).items)
      let laneTasks = boardTasks.filter {
        TaskBoardColumn(status: $0["status"]?.string ?? "") == selectedBoardColumn
      }
      return List {
        Section {
          TaskStatusSummaryStrip(
            summary: currentSummary,
            selectedColumn: selectedBoardColumn,
            compactGrid: true
          ) { column in
            selectedBoardColumn = column
          }
          .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
          .listRowBackground(Color.clear)
        }

        Section {
          if laneTasks.isEmpty {
            Text("No tasks in \(selectedBoardColumn.rawValue).")
              .font(.callout)
              .foregroundStyle(.secondary)
          }
          ForEach(laneTasks, id: \.id) { task in
            NavigationLink(value: MobileDestination.task(task.id ?? "", list: boardQuery)) {
              TaskIssueRow(
                task: task, project: model.name(for: task["project_id"]?.string),
                assignee: model.name(for: task["assignee_id"]?.string))
            }
            .accessibilityIdentifier("task-row-\(task.id ?? "")")
          }
          PhonePager(model: model, query: boardQuery)
        } header: {
          HStack {
            Text(selectedBoardColumn.rawValue)
            Spacer()
            Text("\(currentSummary.count(for: selectedBoardColumn))")
              .monospacedDigit()
          }
        }
      }
      .listStyle(.insetGrouped)
      .refreshable { await refreshCurrentView() }
      .accessibilityIdentifier("task-board")
    }

    private var allTasksList: some View {
      let tasks = session.navigation.taskFilters.matching(model.resource(listQuery).items)
      return VStack(spacing: 0) {
        PhoneResource(state: model.resource(listQuery)) { _ in EmptyView() }.padding(
          .horizontal, 16)
        List {
          ForEach(tasks, id: \.id) { task in
            NavigationLink(value: MobileDestination.task(task.id ?? "", list: listQuery)) {
              TaskIssueRow(
                task: task, project: model.name(for: task["project_id"]?.string),
                assignee: model.name(for: task["assignee_id"]?.string))
            }.accessibilityIdentifier("task-row-\(task.id ?? "")")
          }
        }.listStyle(.plain).accessibilityIdentifier("task-list")
          .overlay {
            if model.resource(listQuery).value != nil && tasks.isEmpty {
              ContentUnavailableView("No matching tasks", systemImage: "checklist")
                .accessibilityIdentifier("tasks-empty")
            }
          }
          .refreshable { await refreshCurrentView() }
        PhonePager(model: model, query: listQuery)
      }
    }
  }

  struct PhoneTaskDetail: View {
    let session: MobileSession
    let id: String
    let listQuery: ReadQuery
    private var section: MobileTaskSection { session.navigation.taskSections[id] ?? .overview }
    private var model: AppModel { session.model }
    private var activity: Binding<TaskActivityFilter> {
      Binding(
        get: { section.activityFilter },
        set: { session.navigation[section: id] = MobileTaskSection(filter: $0) })
    }

    var body: some View {
      TaskDetailContent(
        model: model, id: id, activityFilter: activity, actionsEnabled: session.manualAvailable,
        showHistory: section == .history, showTechnical: section == .technical
      )
      .id(id).background(Color(.systemBackground))
      .navigationTitle("Task").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Menu {
            Picker("Activity filter", selection: activity) {
              ForEach(TaskActivityFilter.allCases) { filter in
                Text(filter.rawValue).tag(filter)
              }
            }
          } label: {
            Label(activity.wrappedValue.rawValue, systemImage: "line.3.horizontal.decrease")
          }.accessibilityLabel("Activity filter, \(activity.wrappedValue.rawValue)")
            .accessibilityIdentifier("task-section")
        }
      }
      .modifier(TaskActionBar(session: session, taskID: id))
    }
  }

  private struct TaskActionBar: ViewModifier {
    let session: MobileSession
    let taskID: String
    func body(content: Content) -> some View {
      if #available(iOS 26, *) {
        content.safeAreaBar(edge: .bottom) { actions }
      } else {
        content.safeAreaInset(edge: .bottom) { actions.background(.bar) }
      }
    }

    @ViewBuilder private var actions: some View {
      if let task = session.model.resource(ReadQuery(.task, id: taskID)).value {
        let worklog = session.navigation.taskSections[taskID] == .worklogs
        let isAwaiting = task["status"]?.string == "completed"
        let independentAllowed =
          task["policy"]?["independent_verification"]?.boolean != true
          || task["assignee_id"]?.string != session.model.actor?.id
        PhoneActionRow {
          if let destination = session.navigation.retryDiagnostics(for: task, model: session.model)
          {
            NavigationLink(value: destination) {
              Label("Assignee diagnostics", systemImage: "stethoscope")
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("phone-task-assignee-diagnostics")
          }
          if isAwaiting && independentAllowed {
            Button {
              session.model.editor = .init(.taskVerify, target: taskID, basis: task)
            } label: {
              Label("Review result", systemImage: "checkmark.shield")
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!session.manualAvailable)
            .accessibilityIdentifier("phone-task-review-result")
          }
          PhoneAction(
            title: worklog ? "Add worklog" : "Comment",
            symbol: worklog ? "text.alignleft" : "bubble.left", session: session,
            request: .init(worklog ? .worklog : .comment, target: taskID, basis: task))
        }.frame(maxWidth: .infinity).padding(10)
      }
    }
  }

#endif
