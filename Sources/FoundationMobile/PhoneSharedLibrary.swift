#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import SwiftUI

  struct PhoneSharedLibrary: View {
    let session: MobileSession
    var files: Bool
    @State private var kind = ""
    @State private var archived = false
    @State private var failure: String?
    private var model: AppModel { session.model }
    private var query: ReadQuery {
      files
        ? ReadQuery(.files, archived: archived)
        : ReadQuery(.publications, archived: archived, publicationKind: kind)
    }
    var body: some View {
      List {
        Section {
          Toggle(
            files ? "Include deleted references" : "Include archived publications", isOn: $archived)
          if !files {
            Picker("Kind", selection: $kind) {
              Text("All kinds").tag("")
              ForEach(["file", "diary", "skill", "idea"], id: \.self) {
                Text($0.capitalized).tag($0)
              }
            }
            PhoneAction(
              title: "New publication", symbol: "plus", session: session,
              request: .init(.publicationCreate))
          }
          Text(
            files
              ? "Private uploads and exact grants; explicit publication is required for team attachments."
              : "All publications and versions are team-readable, even when scoped to an agent or project."
          )
          .font(.footnote).foregroundStyle(.secondary)
        }
        if let failure { PhoneError(text: failure) }
        if files {
          Section("Upload deliberately selected content") {
            FileUploadPanel(model: model) { _ in Task { await model.load(query, reset: true) } }
          }
          if !model.transferJournals.filter({ !$0.complete }).isEmpty {
            Section("Retained interrupted transfers") {
              ForEach(model.transferJournals.filter { !$0.complete }) { journal in
                Text(journal.declaration["name"]?.string ?? "Transfer")
                if let failure = journal.failure { PhoneError(text: failure) }
                Button("Reconcile and resume exact transfer") {
                  Task {
                    do { try await model.resumeTransfer(journal) } catch {
                      failure = error.localizedDescription
                    }
                  }
                }.disabled(!session.manualAvailable || model.writing)
              }
            }
          }
        }
        PhoneResource(state: model.resource(query)) { _ in
          PhoneIdentifiedRecords(values: model.resource(query).items, kind: query.kind) { item in
            VStack(alignment: .leading, spacing: 14) {
              Text(item[files ? "name" : "title"]?.string ?? "Record").font(.headline)
              if files {
                SharedFileActions(model: model, file: item)
              } else {
                Text(
                  "\(item["kind"]?.string ?? "") / \(item["scope"]?.string ?? "") / team-readable"
                )
                .font(.caption).foregroundStyle(.secondary)
                AttachmentContent(model: model, record: item)
                if let id = item.id {
                  if mayEdit(item) {
                    PhoneAction(
                      title: "Edit / archive", symbol: "pencil", session: session,
                      request: .init(.publicationEdit, target: id, basis: item))
                  }
                  NavigationLink(
                    "Immutable versions",
                    value: MobileDestination.records(
                      .init(.publicationVersions, id: id), title: "Publication versions"))
                }
              }
              PhoneRecord(value: item, title: "Hash, version and provenance")
            }.padding(.vertical, 8)
          }
          PhonePager(model: model, query: query)
        }
      }
      .navigationTitle(files ? "Files & transfers" : "Diaries, skills & ideas")
      .task(id: query) {
        model.activeQueries = [query]
        await model.load(query)
        if files {
          do { try await model.refreshTransfers() } catch { failure = error.localizedDescription }
        }
      }
    }
    private func mayEdit(_ item: JSONValue) -> Bool {
      item["created_by"]?.string == model.actor?.id
        || (item["allow_project_edits"]?.boolean == true && item["scope"]?.string == "project"
          && model.projects.contains {
            $0.id == item["target_id"]?.string && $0["archived"]?.boolean == false
              && $0["delegates"]?.array?.contains(.string(model.actor?.id ?? "")) == true
          })
    }
  }
#endif
