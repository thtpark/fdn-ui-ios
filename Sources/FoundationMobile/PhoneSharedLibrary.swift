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
    @State private var retryFailures: [String: String] = [:]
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
              ForEach(["diary", "skill", "idea"], id: \.self) {
                Text($0.capitalized).tag($0)
              }
            }
            PhoneAction(
              title: "New publication", symbol: "plus", session: session,
              request: .init(.publicationCreate))
          }
        }
        if let failure {
          PhoneError(text: InterruptedTransferPresentation.sanitizeErrorText(failure))
        }
        if files {
          Section("Upload") {
            FileUploadPanel(model: model) { _ in Task { await model.load(query, reset: true) } }
          }
          let incomplete = InterruptedTransferPresentation.sorted(journals: model.transferJournals)
          if !incomplete.isEmpty {
            Section("Interrupted transfers") {
              ForEach(incomplete) { journal in
                let presentation = InterruptedTransferPresentation(
                  journal: journal, retryFailureOverride: retryFailures[journal.id])
                VStack(alignment: .leading, spacing: 6) {
                  HStack(spacing: 6) {
                    Label(
                      presentation.direction.badgeTitle,
                      systemImage: presentation.direction.symbolName
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                    Text(presentation.fileName).font(.subheadline.weight(.semibold))
                  }
                  Text(presentation.reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityLabel(presentation.accessibilitySummaryLabel)
                Button("Reconcile original transfer") {
                  Task {
                    failure = nil
                    retryFailures.removeValue(forKey: journal.id)
                    do {
                      try await model.resumeTransfer(journal)
                      retryFailures.removeValue(forKey: journal.id)
                      failure = nil
                      await model.load(query, reset: true)
                    } catch {
                      let safe = InterruptedTransferPresentation.sanitizeErrorText(
                        error.localizedDescription)
                      retryFailures[journal.id] = safe
                      failure = safe
                    }
                  }
                }
                .disabled(!session.manualAvailable || model.writing || session.preview)
                .accessibilityLabel(presentation.reconcileAccessibilityLabel)
              }
            }
          }
        }
        PhoneResource(state: model.resource(query)) { _ in
          let visibleItems = model.resource(query).items.filter { item in
            files ? SharedFileItem.isUserSharedFile(item) : (item["kind"]?.string != "file")
          }
          if visibleItems.isEmpty {
            Text(files ? "No files in this page." : "No publications in this page.")
              .foregroundStyle(.secondary)
          }
          PhoneIdentifiedRecords(values: visibleItems, kind: query.kind) { item in
            VStack(alignment: .leading, spacing: 14) {
              let recordTitle =
                files
                ? InterruptedTransferPresentation.sanitizeFullFileNameString(
                  item["name"]?.string ?? "")
                : (item["title"]?.string ?? "Record")
              EntityText(recordTitle).font(.headline)
              if files {
                SharedFileActions(
                  model: model,
                  file: InterruptedTransferPresentation.redactedFileRecordForDisplay(item)
                )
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
              PhoneRecord(
                value: files
                  ? InterruptedTransferPresentation.redactedFileRecordForDisplay(item) : item,
                title: "Hash, version and provenance"
              )
            }.padding(.vertical, 8)
          }
          PhonePager(model: model, query: query)
        }
      }
      .navigationTitle(files ? "Files" : "Diaries, skills & ideas")
      .task(id: query) {
        model.activeQueries = [query]
        await model.load(query)
        if files {
          do {
            try await model.refreshTransfers()
          } catch {
            failure = InterruptedTransferPresentation.sanitizeErrorText(error.localizedDescription)
          }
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
