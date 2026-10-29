#if os(iOS)
  import FoundationCore
  import SwiftUI

  struct PhoneNotes: View {
    let session: MobileSession
    @State private var scope = "company"
    @State private var target = ""
    private var model: AppModel { session.model }
    private var query: ReadQuery {
      ReadQuery(.note, id: scope == "company" ? "" : target, scope: scope)
    }
    var body: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          Picker("Scope", selection: $scope) {
            Text("Company").tag("company")
            Text("Project").tag("project")
            Text("Agent").tag("agent")
          }.pickerStyle(.segmented)
          if scope != "company" {
            Picker("Target", selection: $target) {
              Text("Choose").tag("")
              ForEach(scope == "project" ? model.projects : model.agents, id: \.id) { item in
                Text(item["name"]?.string ?? item.id ?? "Unknown").tag(item.id ?? "")
              }
            }
          }
          Text(
            "Shared with the team. Publishing affects future invocations, not a current pinned call or task approval."
          )
          .font(.footnote).foregroundStyle(.secondary)
          if scope == "company" || !target.isEmpty {
            PhoneResource(state: model.resource(query)) { note in
              PhoneCard {
                PhoneTimestamp(seconds: note["updated_at"]?.integer, label: "Updated")
                Text(model.name(for: note["updated_by"]?.string)).font(.caption).foregroundStyle(
                  .secondary)
                Text(note["content"]?.string ?? "Content not supplied").textSelection(.enabled)
                PhoneAction(
                  title: "Edit shared note", symbol: "pencil", session: session,
                  request: .init(.note, target: note.id ?? "", basis: note))
                NavigationLink("Latest retained history") {
                  PhoneRecords(
                    session: session, query: ReadQuery(.noteHistory, id: query.id, scope: scope),
                    title: "Note history")
                }
                PhoneRecord(value: note)
              }
            }
          }
        }.padding(20).frame(maxWidth: 850).frame(maxWidth: .infinity)
      }.background(Color(.systemGroupedBackground)).navigationTitle("Notes")
        .task(id: query) {
          model.section = .notes
          guard scope == "company" || !target.isEmpty else { return }
          model.activeQueries = [query]
          await model.load(query)
        }
    }
  }
#endif
