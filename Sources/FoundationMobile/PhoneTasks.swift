#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI

  struct PhoneTasks: View {
    let session: MobileSession
    @AppStorage("foundation.tasks.viewMode") private var viewMode = TaskViewMode.list.rawValue
    private var model: AppModel { session.model }
    private var query: ReadQuery {
      session.navigation.taskQuery(actorID: model.actor?.id)
    }
    var body: some View {
      @Bindable var navigation = session.navigation
      let tasks = navigation.taskFilters.matching(model.resource(query).items)
      VStack(spacing: 0) {
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            Picker("Task view", selection: $viewMode) {
              ForEach(TaskViewMode.allCases, id: \.self) { mode in
                Label(
                  mode.rawValue, systemImage: mode == .board ? "rectangle.split.3x1" : "list.bullet"
                )
                .tag(mode.rawValue)
              }
            }.pickerStyle(.segmented).frame(maxWidth: 200)
              .accessibilityIdentifier("task-view-mode")
            Spacer()
            if model.resource(query).value != nil {
              Text("\(tasks.count) loaded").font(.caption).foregroundStyle(.secondary)
            }
          }
          TaskFilterToolbar(model: model, filters: $navigation.taskFilters)
        }.padding(.horizontal, 16).padding(.vertical, 10).background(.bar)
        Divider()
        PhoneResource(state: model.resource(query)) { _ in EmptyView() }.padding(.horizontal, 16)
        if viewMode == TaskViewMode.board.rawValue {
          TaskBoardView(tasks: tasks) { task in
            NavigationLink(value: MobileDestination.task(task.id ?? "", list: query)) {
              TaskIssueRow(
                task: task, project: model.name(for: task["project_id"]?.string),
                assignee: model.name(for: task["assignee_id"]?.string))
            }
            .buttonStyle(.plain).accessibilityIdentifier("task-row-\(task.id ?? "")")
          }
        } else {
          List {
            ForEach(tasks, id: \.id) { task in
              NavigationLink(value: MobileDestination.task(task.id ?? "", list: query)) {
                TaskIssueRow(
                  task: task, project: model.name(for: task["project_id"]?.string),
                  assignee: model.name(for: task["assignee_id"]?.string))
              }.accessibilityIdentifier("task-row-\(task.id ?? "")")
            }
          }.listStyle(.plain).accessibilityIdentifier("task-list")
            .overlay {
              if model.resource(query).value != nil && tasks.isEmpty {
                ContentUnavailableView("No matching tasks", systemImage: "checklist")
                  .accessibilityIdentifier("tasks-empty")
              }
            }
            .refreshable { await model.load(query) }
        }
        PhonePager(model: model, query: query)
      }.navigationTitle("Tasks").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .primaryAction) {
            Button {
              model.editor = .init(.taskCreate)
            } label: {
              Label("Create task", systemImage: "plus")
            }.disabled(!session.manualAvailable).accessibilityIdentifier("task-create")
          }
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
        PhoneActionRow {
          PhoneAction(
            title: worklog ? "Add worklog" : "Comment",
            symbol: worklog ? "text.alignleft" : "bubble.left", session: session,
            request: .init(worklog ? .worklog : .comment, target: taskID, basis: task))
          PhoneAction(
            title: "Edit details", symbol: "pencil", session: session,
            request: .init(.taskEdit, target: taskID, basis: task))
        }.frame(maxWidth: .infinity).padding(10)
      }
    }
  }

#endif
