#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI

  struct PhoneNotes: View {
    let session: MobileSession
    private var scope: String { session.navigation.noteScope }
    private var target: String { session.navigation.noteTargets[scope] ?? "" }
    private var model: AppModel { session.model }
    private var query: ReadQuery {
      ReadQuery(.note, id: scope == "company" ? "" : target, scope: scope)
    }
    var body: some View {
      @Bindable var navigation = session.navigation
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          Picker("Scope", selection: $navigation.noteScope) {
            Text("Company").tag("company")
            Text("Project").tag("project")
            Text("Agent").tag("agent")
          }.pickerStyle(.segmented)
          if scope != "company" {
            Picker("Target", selection: $navigation[noteTarget: scope]) {
              Text("Choose").tag("")
              ForEach(scope == "project" ? model.projects : model.agents, id: \.id) { item in
                Text(item["name"]?.string ?? item.id ?? "Unknown").tag(item.id ?? "")
              }
            }
            .accessibilityIdentifier("notes-target-picker")
          }
          Text("Shared with the team").font(.footnote).foregroundStyle(.secondary)
          if scope == "company" || !target.isEmpty {
            PhoneResource(state: model.resource(query)) { note in
              PhoneCard {
                Text("Revision \(note["revision"]?.display ?? "?")").font(.caption)
                PhoneTimestamp(seconds: note["updated_at"]?.integer, label: "Updated")
                EntityLink(note["updated_by"]?.string).font(.caption).foregroundStyle(
                  .secondary)
                MarkdownContent(
                  note["content"]?.string.map { $0.isEmpty ? "No notes yet." : $0 }
                    ?? "Content not supplied"
                ).textSelection(.enabled)
                PhoneAction(
                  title: "Edit shared note", symbol: "pencil", session: session,
                  request: .init(.note, target: note.id ?? "", basis: note))
                NavigationLink(
                  "Latest retained history",
                  value: MobileDestination.records(
                    ReadQuery(.noteHistory, id: query.id, scope: scope), title: "Note history"))
                PhoneRecord(value: note)
              }
            }
          } else {
            ContentUnavailableView(
              scope == "project" ? "Choose a project" : "Choose an agent", systemImage: "note.text")
          }
        }.padding(20).frame(maxWidth: 850).frame(maxWidth: .infinity)
      }.background(Color(.systemGroupedBackground)).navigationTitle("Notes")
    }
  }
#endif
