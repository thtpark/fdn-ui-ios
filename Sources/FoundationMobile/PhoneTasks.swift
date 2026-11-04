#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI

  struct PhoneTasks: View {
    let session: MobileSession
    private var model: AppModel { session.model }
    private var query: ReadQuery {
      session.navigation.taskQuery(actorID: model.actor?.id)
    }
    var body: some View {
      @Bindable var navigation = session.navigation
      let tasks = model.resource(query).items.filter {
        navigation.taskSearch.isEmpty
          || ($0["title"]?.string ?? "").localizedCaseInsensitiveContains(navigation.taskSearch)
      }
      List {
        Section {
          Toggle("Assigned to me", isOn: $navigation.taskMine)
          Picker("Status", selection: $navigation.taskStatus) {
            Text("All").tag("")
            ForEach(
              [
                "draft", "backlogged", "todo", "in-progress", "paused", "completed", "done",
                "cancelled", "wont-do",
              ], id: \.self
            ) {
              Text($0).tag($0)
            }
          }.accessibilityIdentifier("task-status-filter")
          PhoneAction(
            title: "Create task", symbol: "plus", session: session, request: .init(.taskCreate))
        }
        Section {
          PhoneResource(state: model.resource(query)) { _ in
            if tasks.isEmpty {
              Text("No matching loaded tasks.").foregroundStyle(.secondary)
                .accessibilityIdentifier("tasks-empty")
            }
            ForEach(tasks, id: \.id) { task in
              if let id = task.id {
                NavigationLink(value: MobileDestination.task(id, list: query)) {
                  VStack(alignment: .leading, spacing: 9) {
                    Text(task["title"]?.string ?? "Task").font(.headline)
                    Text(model.name(for: task["project_id"]?.string)).font(.subheadline)
                    Text(task["status"]?.string ?? "Unknown state").font(.caption).foregroundStyle(
                      .secondary)
                    if task["status"]?.string == "completed" {
                      Text(
                        task["policy"]?["independent_verification"]?.boolean == true
                          ? "Awaiting independent verification" : "Awaiting verification"
                      ).font(.caption).foregroundStyle(.secondary)
                    }
                  }.padding(.vertical, 8)
                }.accessibilityIdentifier("task-row-\(id)")
              }
            }
            PhonePager(model: model, query: query)
          }
        } header: {
          Text(
            model.resource(query).value == nil
              ? "Tasks"
              : navigation.taskSearch.isEmpty
                ? "\(model.resource(query).items.count) tasks loaded"
                : "\(tasks.count) of \(model.resource(query).items.count) loaded tasks")
        }
      }.navigationTitle("Tasks").searchable(
        text: $navigation.taskSearch, prompt: "Filter loaded tasks")
    }
  }

  struct PhoneTaskDetail: View {
    let session: MobileSession
    let id: String
    let listQuery: ReadQuery
    private var section: MobileTaskSection { session.navigation.taskSections[id] ?? .overview }
    private var model: AppModel { session.model }
    private var query: ReadQuery { ReadQuery(.task, id: id) }
    private var extra: ReadQuery? {
      section.query(taskID: id)
    }
    var body: some View {
      @Bindable var navigation = session.navigation
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 20) {
          PhoneResource(state: model.resource(query)) { task in
            Text(task["title"]?.string ?? "Task").font(.largeTitle.bold()).textSelection(.enabled)
            Text(
              "\(model.name(for: task["project_id"]?.string)) / \(model.name(for: task["assignee_id"]?.string))"
            )
            .foregroundStyle(.secondary)
            Text(
              "Spec \(task["spec_generation"]?.display ?? "?") / Result \(task["result_generation"]?.display ?? "?") / Revision \(task["revision"]?.display ?? "?")"
            )
            .font(.caption).foregroundStyle(.secondary)
            switch section {
            case .overview:
              PhoneCard {
                Text("Instructions").font(.title2.bold())
                AttachmentContent(model: model, record: task, field: "description")
              }
              PhoneCard {
                Text("Acceptance criteria").font(.title2.bold())
                AttachmentContent(
                  model: model, record: task, field: "acceptance_criteria", showFiles: false)
              }
              PhoneCard {
                Text("Assignment and policy").font(.title2.bold())
                ForEach(
                  [
                    "provider", "model", "workspace_ref", "priority", "importance", "waiting",
                    "readiness", "clarity", "verification", "policy", "retry_policy", "result",
                  ], id: \.self
                ) { key in
                  if let value = task[key] {
                    PhoneRecord(
                      value: value, title: key.replacingOccurrences(of: "_", with: " ").capitalized)
                  }
                }
              }
            case .comments:
              PhoneDiscussion(session: session, taskID: id, task: task, worklogs: false)
            case .worklogs:
              PhoneDiscussion(session: session, taskID: id, task: task, worklogs: true)
            case .runs, .history:
              if let extra {
                PhoneResource(state: model.resource(extra)) { value in
                  PhoneIdentifiedRecords(
                    values: value.array ?? [], kind: section == .history ? .taskHistory : .runs
                  ) { record in
                    PhoneCard {
                      Text(record[section == .history ? "action" : "kind"]?.string ?? "Record")
                        .font(.headline)
                      PhoneTimestamp(
                        seconds: record[section == .history ? "created_at" : "started_at"]?.integer,
                        label: section == .history ? "Recorded" : "Started")
                      if section == .runs {
                        PhoneTimestamp(seconds: record["finished_at"]?.integer, label: "Finished")
                        Text(record["summary"]?.string ?? "Summary not supplied").textSelection(
                          .enabled)
                      }
                      PhoneRecord(value: record)
                    }
                  }
                }
              }
            case .technical: PhoneCard { PhoneRecord(value: task) }
            }
            PhoneCard {
              DisclosureGroup("More actions") {
                ForEach(
                  [
                    EditorKind.taskAssign, .taskProvider, .taskStatus, .taskApprove, .taskVerify,
                    .taskStop, .taskWithdraw, .taskArchive,
                  ], id: \.rawValue
                ) { kind in
                  Button {
                    model.editor = .init(kind, target: id, basis: task)
                  } label: {
                    Text(kind.title).frame(minHeight: 44)
                  }.disabled(!session.manualAvailable)
                }
              }
            }
          }
        }.padding(20).frame(maxWidth: 850).frame(maxWidth: .infinity)
      }.background(Color(.systemGroupedBackground))
        .navigationTitle("Task").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .primaryAction) {
            Menu {
              Picker("Task section", selection: $navigation[section: id]) {
                ForEach(MobileTaskSection.allCases, id: \.self) { Text($0.rawValue).tag($0) }
              }
            } label: {
              Label(section.rawValue, systemImage: "chevron.down")
            }.accessibilityLabel("Task section, \(section.rawValue)")
              .accessibilityIdentifier("task-section")
          }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
          if let task = model.resource(query).value { TaskStatusBanner(task: task) }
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

  private struct PhoneDiscussion: View {
    let session: MobileSession
    let taskID: String
    let task: JSONValue
    let worklogs: Bool
    private var model: AppModel { session.model }
    private var query: ReadQuery { ReadQuery(.discussion, id: taskID) }
    var body: some View {
      let discussion = model.discussion(taskID)
      LazyVStack(alignment: .leading, spacing: 18) {
        if !worklogs {
          PhoneAction(
            title: "Start a thread", symbol: "plus.bubble", session: session,
            request: .init(.comment, target: taskID, basis: task))
        }
        PhoneResource(state: model.resource(query)) { _ in
          ForEach(discussion.issues, id: \.self) { PhoneError(text: $0) }
          if worklogs {
            Text("\(discussion.worklogs.count) worklogs loaded").font(.caption).foregroundStyle(
              .secondary)
            if discussion.worklogs.isEmpty {
              Text("No worklogs loaded.").foregroundStyle(.secondary)
            }
            ForEach(discussion.worklogs, id: \.id) { entry in
              PhoneCard { PhoneEntry(session: session, taskID: taskID, entry: entry) }
            }
          } else {
            Text("\(discussion.threads.count) comment threads loaded").font(.caption)
              .foregroundStyle(.secondary)
            if discussion.threads.isEmpty {
              Text("No comment threads loaded.").foregroundStyle(.secondary)
            }
            ForEach(discussion.contextIDs, id: \.self) { id in
              if let failure = model.resource(ReadQuery(.entry, id: id)).failure {
                PhoneError(text: failure)
              }
            }
            if !discussion.missingAncestorIDs.isEmpty {
              Button("Load earlier thread context") {
                Task { await model.loadCommentAncestors(taskID) }
              }
            }
            ForEach(discussion.threads) { thread in
              PhoneCard {
                if let original = thread.original {
                  if original["kind"]?.string == "worklog" {
                    Text("Comments on a worklog").font(.headline)
                    DisclosureGroup("Original worklog context") {
                      PhoneEntry(session: session, taskID: taskID, entry: original)
                    }
                  } else {
                    Text("Original comment").font(.caption).foregroundStyle(.secondary)
                    PhoneEntry(session: session, taskID: taskID, entry: original)
                  }
                } else {
                  Text("Starting comment not loaded yet.").foregroundStyle(.secondary)
                }
                ForEach(thread.replies, id: \.id) { reply in
                  Divider()
                  PhoneEntry(session: session, taskID: taskID, entry: reply).padding(.leading, 14)
                }
              }
            }
          }
          PhonePager(model: model, query: query)
        }
      }.accessibilityIdentifier(worklogs ? "task-worklogs" : "task-comments")
        .task(id: worklogs ? nil : model.resource(query).capturedAt) {
          if !worklogs { await model.loadCommentAncestors(taskID, refresh: true) }
        }
    }
  }

  private struct PhoneEntry: View {
    let session: MobileSession
    let taskID: String
    let entry: JSONValue
    var body: some View {
      VStack(alignment: .leading, spacing: 12) {
        Text(session.model.name(for: entry["author_id"]?.string)).font(.headline)
        PhoneTimestamp(
          seconds: entry["created_at"]?.integer,
          label: entry["kind"]?.string == "worklog" ? "Recorded" : "Posted")
        if let edited = entry["updated_at"]?.integer, edited > (entry["created_at"]?.integer ?? 0) {
          PhoneTimestamp(seconds: edited, label: "Edited")
        }
        AttachmentContent(model: session.model, record: entry)
        PhoneAction(
          title: entry["kind"]?.string == "worklog" ? "Comment on worklog" : "Reply",
          symbol: "arrowshape.turn.up.left",
          session: session, request: .init(.comment, target: taskID, basis: entry))
        if entry["kind"]?.string == "comment",
          entry["author_id"]?.string == session.model.actor?.id, let id = entry.id
        {
          PhoneAction(
            title: "Edit", symbol: "pencil", session: session,
            request: .init(.commentEdit, target: id, basis: entry))
        }
        PhoneRecord(value: entry, title: "Entry, parent and generation")
      }
    }
  }
#endif
