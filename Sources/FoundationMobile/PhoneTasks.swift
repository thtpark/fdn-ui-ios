#if os(iOS)
  import FoundationCore
  import SwiftUI

  struct PhoneTasks: View {
    let session: MobileSession
    @State private var mine = true
    @State private var search = ""
    @State private var status = ""
    private var model: AppModel { session.model }
    private var query: ReadQuery {
      ReadQuery(.tasks, assignee: mine ? model.actor?.id ?? "" : "", status: status)
    }
    var body: some View {
      List {
        Section {
          Toggle("Assigned to me", isOn: $mine)
          Picker("Status", selection: $status) {
            Text("All").tag("")
            ForEach(
              [
                "draft", "backlogged", "todo", "in-progress", "paused", "completed", "done",
                "cancelled", "wont-do",
              ], id: \.self
            ) {
              Text($0).tag($0)
            }
          }
          PhoneAction(
            title: "Create task", symbol: "plus", session: session, request: .init(.taskCreate))
        }
        Section("\(model.resource(query).items.count) tasks loaded") {
          PhoneResource(state: model.resource(query)) { _ in
            ForEach(
              model.resource(query).items.filter {
                search.isEmpty
                  || ($0["title"]?.string ?? "").localizedCaseInsensitiveContains(search)
              }, id: \.id
            ) { task in
              if let id = task.id {
                NavigationLink {
                  PhoneTaskDetail(session: session, id: id, listQuery: query)
                } label: {
                  VStack(alignment: .leading, spacing: 9) {
                    Text(task["title"]?.string ?? "Task").font(.headline)
                    Text(model.name(for: task["project_id"]?.string)).font(.subheadline)
                    Text(task["status"]?.string ?? "Unknown state").font(.caption).foregroundStyle(
                      .secondary)
                    if task["status"]?.string == "completed" {
                      Text("Awaiting independent verification").font(.caption).foregroundStyle(
                        .blue)
                    }
                  }.padding(.vertical, 8)
                }
              }
            }
            PhonePager(model: model, query: query)
          }
        }
      }.navigationTitle("Tasks").searchable(text: $search, prompt: "Filter loaded tasks")
        .task(id: query) {
          model.section = .tasks
          model.activeQueries = [query]
          await model.load(query)
        }
    }
  }

  private enum PhoneTaskSection: String, CaseIterable {
    case overview = "Overview"
    case comments = "Comments"
    case worklogs = "Worklogs"
    case runs = "Runs & result"
    case history = "History"
    case technical = "Technical"
  }

  struct PhoneTaskDetail: View {
    let session: MobileSession
    let id: String
    let listQuery: ReadQuery
    @State private var section = PhoneTaskSection.overview
    private var model: AppModel { session.model }
    private var query: ReadQuery { ReadQuery(.task, id: id) }
    private var extra: ReadQuery? {
      switch section {
      case .comments, .worklogs: ReadQuery(.discussion, id: id)
      case .runs: ReadQuery(.runs, id: id)
      case .history: ReadQuery(.taskHistory, id: id)
      default: nil
      }
    }
    var body: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          PhoneResource(state: model.resource(query)) { task in
            Text(task["title"]?.string ?? "Task").font(.largeTitle.bold()).textSelection(.enabled)
            Text(
              "\(model.name(for: task["project_id"]?.string)) / \(model.name(for: task["assignee_id"]?.string))"
            )
            .foregroundStyle(.secondary)
            Text(task["status"]?.string ?? "Unknown state").font(.headline)
            if task["status"]?.string == "completed" {
              Text("Completed; awaiting independent verification.").foregroundStyle(.blue)
            }
            Text(
              "Spec \(task["spec_generation"]?.display ?? "?") / Result \(task["result_generation"]?.display ?? "?") / Revision \(task["revision"]?.display ?? "?")"
            )
            .font(.caption).foregroundStyle(.secondary)
            Picker("Task section", selection: $section) {
              ForEach(PhoneTaskSection.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.menu).accessibilityIdentifier("task-section")
            switch section {
            case .overview:
              PhoneCard {
                Text("Instructions").font(.title2.bold())
                Text(task["description"]?.string ?? "Not supplied").textSelection(.enabled)
              }
              PhoneCard {
                Text("Acceptance criteria").font(.title2.bold())
                Text(task["acceptance_criteria"]?.string ?? "Not supplied").textSelection(.enabled)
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
                  ForEach(Array((value.array ?? []).enumerated()), id: \.offset) { _, record in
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
              Text("Explicit task decisions").font(.headline)
              Text(
                "These actions retain the server's authority, revision and independent-verifier checks. They do not execute work on this phone."
              )
              .font(.footnote).foregroundStyle(.secondary)
              ForEach(
                [
                  EditorKind.taskAssign, .taskProvider, .taskStatus, .taskApprove, .taskVerify,
                  .taskStop, .taskWithdraw, .taskArchive,
                ], id: \.rawValue
              ) { kind in
                PhoneAction(
                  title: kind.title, symbol: "checkmark.circle", session: session,
                  request: .init(kind, target: id, basis: task))
              }
            }
          }
        }.padding(20).frame(maxWidth: 850).frame(maxWidth: .infinity)
      }.background(Color(.systemGroupedBackground))
        .navigationTitle("Task").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
          if let task = model.resource(query).value {
            HStack {
              PhoneAction(
                title: "Comment", symbol: "bubble.left", session: session,
                request: .init(.comment, target: id, basis: task))
              PhoneAction(
                title: "Edit details", symbol: "pencil", session: session,
                request: .init(.taskEdit, target: id, basis: task))
            }.frame(maxWidth: .infinity).padding(10).background(.bar)
          }
        }
        .task(id: extra) {
          model.section = .tasks
          model.activeQueries = [listQuery, query] + (extra.map { [$0] } ?? [])
          await model.load(query)
          if let extra { await model.load(extra) }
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
      VStack(alignment: .leading, spacing: 18) {
        PhoneAction(
          title: worklogs ? "Add worklog" : "Start a thread",
          symbol: worklogs ? "text.alignleft" : "plus.bubble",
          session: session,
          request: .init(worklogs ? .worklog : .comment, target: taskID, basis: task))
        PhoneResource(state: model.resource(query)) { _ in
          ForEach(discussion.issues, id: \.self) { PhoneError(text: $0) }
          if worklogs {
            Text("\(discussion.worklogs.count) worklogs loaded").font(.caption).foregroundStyle(
              .secondary)
            ForEach(discussion.worklogs, id: \.id) { entry in
              PhoneCard { PhoneEntry(session: session, taskID: taskID, entry: entry) }
            }
          } else {
            Text("\(discussion.threads.count) comment threads loaded").font(.caption)
              .foregroundStyle(.secondary)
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
          Text(
            "Comments and worklogs share CLI pages but stay in separate views. Counts describe loaded records."
          )
          .font(.footnote).foregroundStyle(.secondary)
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
        Text(entry["body"]?.string ?? "Not supplied").textSelection(.enabled)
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
