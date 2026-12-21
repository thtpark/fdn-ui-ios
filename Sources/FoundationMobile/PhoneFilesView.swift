#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import PhotosUI
  import SwiftUI
  import UIKit
  import UniformTypeIdentifiers

  struct PhoneFilesView: View {
    let session: MobileSession
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("foundation.mobile.files.viewMode") private var viewModeRaw =
      SharedFileViewMode.icons.rawValue
    @State private var location: SharedFileLocation = .all
    @State private var search = ""
    @State private var sortField: SharedFileSortField = .date
    @State private var sortAscending = false
    @State private var showingFileImporter = false
    @State private var showingPhotoPicker = false
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var inspectedItem: SharedFileItem?
    @State private var sharingItem: SharedFileItem?
    @State private var deletingItem: SharedFileItem?
    @State private var pendingAfterInspectorDismiss: (() -> Void)?
    @State private var uploading = false
    @State private var failure: String?
    @State private var retryFailures: [String: String] = [:]

    private var model: AppModel { session.model }

    private var viewMode: SharedFileViewMode {
      SharedFileViewMode(rawValue: viewModeRaw) ?? .icons
    }

    private var includeDeleted: Bool {
      location == .deleted
    }

    private var query: ReadQuery {
      ReadQuery(.files, archived: includeDeleted)
    }

    private var allLoadedItems: [SharedFileItem] {
      SharedFileItem.items(from: model.resource(query).items)
    }

    private var displayedItems: [SharedFileItem] {
      InterruptedTransferPresentation.filteredFileItems(
        from: allLoadedItems,
        location: location,
        search: search,
        sort: sortField,
        ascending: sortAscending,
        actorID: model.actor?.id,
        nameFor: model.name(for:)
      )
    }

    private var incompleteTransfers: [FileTransferJournal] {
      InterruptedTransferPresentation.sorted(journals: model.transferJournals)
    }

    private var canReconcileTransfers: Bool {
      session.manualAvailable && !model.writing && !session.preview
    }

    private var reconcileDisabledNotice: String? {
      guard !canReconcileTransfers, !model.writing else { return nil }
      if session.preview {
        return "Preview mode — file reconciliation is disabled."
      }
      if !model.connected {
        return "Connect in manual mode to reconcile interrupted transfers."
      }
      if model.actor?.mode != "manual" {
        return "Switch to manual mode to reconcile interrupted transfers."
      }
      return "Manual writes are currently unavailable."
    }

    var body: some View {
      VStack(spacing: 0) {
        locationBar
        Divider()
        if let failure {
          PhoneError(text: InterruptedTransferPresentation.sanitizeErrorText(failure))
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .accessibilityIdentifier("phone-files-error-banner")
        }
        if !incompleteTransfers.isEmpty {
          interruptedTransfersStrip
          Divider()
        }
        contentBody
      }
      .background(Color(.systemGroupedBackground))
      .searchable(
        text: $search,
        placement: .navigationBarDrawer(displayMode: .always),
        prompt: "Search shared files"
      )
      .navigationTitle("Files")
      .toolbar {
        ToolbarItemGroup(placement: .topBarTrailing) {
          Menu {
            Picker(
              "View",
              selection: Binding(
                get: { viewMode },
                set: { viewModeRaw = $0.rawValue }
              )
            ) {
              ForEach(SharedFileViewMode.allCases) { mode in
                Label(mode.title, systemImage: mode.symbol).tag(mode)
              }
            }
            Divider()
            Picker("Sort By", selection: $sortField) {
              ForEach(SharedFileSortField.allCases) { field in
                Text(field.title).tag(field)
              }
            }
            Button {
              sortAscending.toggle()
            } label: {
              Label(
                sortAscending ? "Ascending" : "Descending",
                systemImage: sortAscending ? "arrow.up" : "arrow.down"
              )
            }
          } label: {
            Label("View & Sort", systemImage: "ellipsis.circle")
          }
          .accessibilityIdentifier("phone-files-view-menu")

          Menu {
            Button {
              showingFileImporter = true
            } label: {
              Label("Upload File...", systemImage: "folder")
            }
            Button {
              showingPhotoPicker = true
            } label: {
              Label("Photo or Video...", systemImage: "photo.on.rectangle")
            }
          } label: {
            if uploading {
              ProgressView()
            } else {
              Label("Upload", systemImage: "plus")
            }
          }
          .disabled(uploading || !session.manualAvailable || model.writing || session.preview)
          .accessibilityIdentifier("phone-files-upload-menu")
        }
      }
      .fileImporter(
        isPresented: $showingFileImporter,
        allowedContentTypes: [.item, .data, .content],
        allowsMultipleSelection: true
      ) { result in
        switch result {
        case .success(let urls):
          Task { await uploadURLs(urls) }
        case .failure(let error):
          failure = InterruptedTransferPresentation.sanitizeErrorText(error.localizedDescription)
        }
      }
      .photosPicker(
        isPresented: $showingPhotoPicker,
        selection: $selectedPhotos,
        maxSelectionCount: 8,
        matching: .any(of: [.images, .videos])
      )
      .onChange(of: selectedPhotos) { _, items in
        guard !items.isEmpty else { return }
        let picked = items
        selectedPhotos = []
        Task { await uploadPhotos(picked) }
      }
      .sheet(
        item: $inspectedItem,
        onDismiss: {
          if let action = pendingAfterInspectorDismiss {
            pendingAfterInspectorDismiss = nil
            action()
          }
        }
      ) { item in
        PhoneFileInspectorSheet(
          session: session,
          item: item,
          onShare: {
            pendingAfterInspectorDismiss = { sharingItem = item }
            inspectedItem = nil
          },
          onDelete: {
            pendingAfterInspectorDismiss = { deletingItem = item }
            inspectedItem = nil
          },
          onChatReference: {
            inspectedItem = nil
            model.referenceFileInChat(item)
            session.navigation.tab = .messages
            session.navigation.paths[.messages] = [.aiAssistant]
          }
        )
      }
      .sheet(item: $sharingItem) { item in
        ShareFileSheet(
          model: model,
          item: InterruptedTransferPresentation.safeDisplayFileItem(for: item)
        ) {
          Task { await model.load(query, reset: true) }
        }
      }
      .confirmationDialog(
        "Delete file content?",
        isPresented: Binding(
          get: { deletingItem != nil },
          set: { if !$0 { deletingItem = nil } }
        ),
        presenting: deletingItem
      ) { item in
        Button(
          InterruptedTransferPresentation.deleteConfirmationButtonTitle(for: item),
          role: .destructive
        ) {
          Task { await deleteFile(item) }
        }
        Button("Cancel", role: .cancel) { deletingItem = nil }
      } message: { item in
        Text(InterruptedTransferPresentation.deleteConfirmationMessage(for: item))
      }
      .task(id: query) {
        model.activeQueries = [query]
        await model.load(query)
        do {
          try await model.refreshTransfers()
        } catch {
          failure = InterruptedTransferPresentation.sanitizeErrorText(error.localizedDescription)
        }
      }
    }

    private var locationBar: some View {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          ForEach(SharedFileLocation.allCases) { loc in
            let selected = location == loc
            Button {
              location = loc
            } label: {
              Label(loc.shortTitle, systemImage: loc.symbol)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                  selected
                    ? Color.accentColor.opacity(0.16) : Color(.secondarySystemGroupedBackground),
                  in: Capsule()
                )
                .foregroundStyle(selected ? Color.accentColor : .primary)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("phone-files-location-\(loc.rawValue)")
          }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
      }
      .background(Color(.systemBackground))
    }

    private var interruptedTransfersStrip: some View {
      ViewThatFits(in: .vertical) {
        interruptedTransfersList
        ScrollView(.vertical) {
          interruptedTransfersList
        }
        .frame(maxHeight: 280)
      }
      .background(Color.orange.opacity(0.10))
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("phone-files-interrupted-transfers-strip")
    }

    private var interruptedTransfersList: some View {
      VStack(alignment: .leading, spacing: 8) {
        if let disabledNotice = reconcileDisabledNotice {
          Label(disabledNotice, systemImage: "lock.fill")
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("interrupted-transfers-disabled-notice")
        }
        ForEach(incompleteTransfers) { journal in
          let presentation = InterruptedTransferPresentation(
            journal: journal,
            retryFailureOverride: retryFailures[journal.id]
          )
          interruptedTransferRow(journal: journal, presentation: presentation)
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
    }

    @ViewBuilder
    private func interruptedTransferRow(
      journal: FileTransferJournal,
      presentation: InterruptedTransferPresentation
    ) -> some View {
      Group {
        if dynamicTypeSize.isAccessibilitySize {
          VStack(alignment: .leading, spacing: 8) {
            interruptedTransferSummary(journal: journal, presentation: presentation)
            interruptedTransferButton(journal: journal, presentation: presentation)
          }
        } else {
          HStack(alignment: .center, spacing: 12) {
            interruptedTransferSummary(journal: journal, presentation: presentation)
            interruptedTransferButton(journal: journal, presentation: presentation)
          }
        }
      }
      .padding(10)
      .background(
        Color(.secondarySystemGroupedBackground).opacity(0.90),
        in: RoundedRectangle(cornerRadius: 10)
      )
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("interrupted-transfer-row-\(journal.id)")
    }

    private func interruptedTransferSummary(
      journal: FileTransferJournal,
      presentation: InterruptedTransferPresentation
    ) -> some View {
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Label(
            presentation.direction.badgeTitle,
            systemImage: presentation.direction.symbolName
          )
          .font(.caption2.weight(.semibold))
          .foregroundStyle(.orange)
          .padding(.horizontal, 7)
          .padding(.vertical, 2)
          .background(Color.orange.opacity(0.16), in: Capsule())

          Text(presentation.fileName)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.primary)
            .lineLimit(2)
            .truncationMode(.middle)
        }
        Text(presentation.reason)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(3)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .ignore)
      .accessibilityAddTraits(.isStaticText)
      .accessibilityLabel(presentation.accessibilitySummaryLabel)
      .accessibilityIdentifier("interrupted-transfer-summary-\(journal.id)")
    }

    private func interruptedTransferButton(
      journal: FileTransferJournal,
      presentation: InterruptedTransferPresentation
    ) -> some View {
      Button {
        Task { await reconcile(journal) }
      } label: {
        Text("Reconcile")
          .font(.footnote.weight(.semibold))
          .frame(minWidth: 44, minHeight: 36)
      }
      .buttonStyle(.bordered)
      .frame(minWidth: 44, minHeight: 44)
      .fixedSize()
      .disabled(!canReconcileTransfers)
      .accessibilityLabel(presentation.reconcileAccessibilityLabel)
      .accessibilityHint(reconcileAccessibilityHint(for: presentation))
      .accessibilityInputLabels(["Reconcile", presentation.reconcileAccessibilityLabel])
      .accessibilityIdentifier("interrupted-transfer-reconcile-\(journal.id)")
    }

    private func reconcileAccessibilityHint(for presentation: InterruptedTransferPresentation)
      -> String
    {
      if canReconcileTransfers {
        return "Resumes or verifies this interrupted \(presentation.direction.actionNoun)."
      }
      if session.preview {
        return "Unavailable in preview mode."
      }
      if model.writing {
        return "Wait for the active operation to finish."
      }
      return "Requires an active connection in manual mode."
    }

    private func reconcile(_ journal: FileTransferJournal) async {
      failure = nil
      retryFailures.removeValue(forKey: journal.id)
      do {
        try await model.resumeTransfer(journal)
        retryFailures.removeValue(forKey: journal.id)
        failure = nil
        await model.load(query, reset: true)
      } catch {
        let safeMessage = InterruptedTransferPresentation.sanitizeErrorText(
          error.localizedDescription)
        retryFailures[journal.id] = safeMessage
        failure = safeMessage
      }
    }

    @ViewBuilder
    private var contentBody: some View {
      if model.resource(query).initialLoading {
        Spacer()
        ProgressView("Loading shared files...")
        Spacer()
      } else if let err = model.resource(query).failure, displayedItems.isEmpty {
        ScrollView {
          PhoneError(text: InterruptedTransferPresentation.sanitizeErrorText(err)).padding(16)
        }
      } else if displayedItems.isEmpty {
        ScrollView {
          VStack(spacing: 14) {
            ContentUnavailableView(
              search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "No files in this page."
                : "No matching files",
              systemImage: location.symbol,
              description: Text(
                location == .deleted
                  ? "Deleted file references retain their receipts here."
                  : "Upload files or photos to share them across Messages, Tasks, Notes, and AI Chat."
              )
            )
            if location != .deleted {
              Button("Upload file...") {
                showingFileImporter = true
              }
              .buttonStyle(.borderedProminent)
              .disabled(uploading || !session.manualAvailable || model.writing || session.preview)
            }
          }
          .padding(.vertical, 36)
          .frame(maxWidth: .infinity)
        }
      } else if viewMode == .icons {
        ScrollView {
          LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 112, maximum: 150), spacing: 14)],
            spacing: 16
          ) {
            ForEach(displayedItems) { item in
              let displayItem = InterruptedTransferPresentation.safeDisplayFileItem(for: item)
              let fullSafeName = InterruptedTransferPresentation.sanitizeFullFileNameString(
                item.name)
              let compactName = InterruptedTransferPresentation.abbreviateFileName(fullSafeName)
              Button {
                inspectedItem = item
              } label: {
                VStack(spacing: 8) {
                  SharedFileThumbnail(model: model, item: displayItem, size: 64)
                  Text(compactName)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .accessibilityLabel(fullSafeName)
                  Text(
                    "\(item.formattedSize) · \(item.sharingLabel(actorID: model.actor?.id, nameFor: model.name(for:)))"
                  )
                  .font(.caption2)
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
                }
                .padding(10)
                .frame(maxWidth: .infinity)
                .background(
                  Color(.secondarySystemGroupedBackground),
                  in: RoundedRectangle(cornerRadius: 12)
                )
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("phone-file-item-\(item.id)")
              .contextMenu { itemContextMenu(item) }
            }
          }
          .padding(16)

          if model.resource(query).nextCursor != nil {
            Button("Load more") {
              Task { await model.load(query, more: true) }
            }
            .buttonStyle(.bordered)
            .padding(.bottom, 16)
          }
        }
      } else {
        List {
          ForEach(displayedItems) { item in
            let displayItem = InterruptedTransferPresentation.safeDisplayFileItem(for: item)
            let fullSafeName = InterruptedTransferPresentation.sanitizeFullFileNameString(item.name)
            let compactName = InterruptedTransferPresentation.abbreviateFileName(fullSafeName)
            let safeKind = InterruptedTransferPresentation.safeKindDescription(
              for: item, fullSafeName: fullSafeName)
            Button {
              inspectedItem = item
            } label: {
              HStack(spacing: 12) {
                SharedFileThumbnail(
                  model: model, item: displayItem, size: 40, allowRemotePreview: false)
                VStack(alignment: .leading, spacing: 3) {
                  Text(compactName)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityLabel(fullSafeName)
                  Text(
                    "\(safeKind) · \(item.formattedSize) · \(item.sharingLabel(actorID: model.actor?.id, nameFor: model.name(for:)))"
                  )
                  .font(.caption)
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                  .font(.caption)
                  .foregroundStyle(.tertiary)
              }
            }
            .accessibilityIdentifier("phone-file-item-\(item.id)")
            .contextMenu { itemContextMenu(item) }
          }

          if model.resource(query).nextCursor != nil {
            Button("Load more") {
              Task { await model.load(query, more: true) }
            }
          }
        }
        .listStyle(.insetGrouped)
      }
    }

    @ViewBuilder
    private func itemContextMenu(_ item: SharedFileItem) -> some View {
      if item.isReady {
        Button {
          sharingItem = item
        } label: {
          Label("Share...", systemImage: "square.and.arrow.up")
        }
        .disabled(!session.manualAvailable || model.writing)
      }
      Button {
        copyToClipboard(item.referenceToken)
        model.showSuccess("Copied \(item.referenceToken) to clipboard.")
      } label: {
        Label("Copy @file Reference", systemImage: "doc.on.doc")
      }
      if model.actor?.founder == true {
        Button {
          model.referenceFileInChat(item)
          session.navigation.tab = .messages
          session.navigation.paths[.messages] = [.aiAssistant]
        } label: {
          Label("Reference in AI assistant", systemImage: "sparkles")
        }
      }
      if item.ownerID == model.actor?.id && !item.isDeleted {
        Divider()
        Button(role: .destructive) {
          deletingItem = item
        } label: {
          Label("Delete Content", systemImage: "trash")
        }
        .disabled(!session.manualAvailable || model.writing)
      }
    }

    private func uploadURLs(_ urls: [URL]) async {
      guard !urls.isEmpty else { return }
      uploading = true
      failure = nil
      defer { uploading = false }
      for url in urls {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let mime =
          UTType(filenameExtension: url.pathExtension)?.preferredMIMEType
          ?? "application/octet-stream"
        do {
          _ = try await model.uploadFile(source: url, mediaType: mime)
        } catch {
          failure = InterruptedTransferPresentation.sanitizeErrorText(error.localizedDescription)
          break
        }
      }
      await model.load(query, reset: true)
    }

    private func uploadPhotos(_ items: [PhotosPickerItem]) async {
      uploading = true
      failure = nil
      defer { uploading = false }
      for item in items {
        do {
          guard let data = try await item.loadTransferable(type: Data.self), !data.isEmpty else {
            continue
          }
          let contentType = item.supportedContentTypes.first ?? .jpeg
          let ext = contentType.preferredFilenameExtension ?? "jpg"
          let mime = contentType.preferredMIMEType ?? "image/jpeg"
          let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("upload_\(UUID().uuidString.prefix(8)).\(ext)")
          try data.write(to: tempURL, options: .atomic)
          defer { try? FileManager.default.removeItem(at: tempURL) }
          _ = try await model.uploadFile(source: tempURL, mediaType: mime)
        } catch {
          failure = InterruptedTransferPresentation.sanitizeErrorText(error.localizedDescription)
          break
        }
      }
      await model.load(query, reset: true)
    }

    private func deleteFile(_ item: SharedFileItem) async {
      deletingItem = nil
      failure = nil
      do {
        _ = try await model.perform(
          .init(
            .fileDelete,
            target: item.id,
            body: .object(["reason": .string("explicit owner-requested content deletion")]),
            revision: item.revision))
        await model.load(query, reset: true)
      } catch {
        failure = InterruptedTransferPresentation.sanitizeErrorText(error.localizedDescription)
      }
    }
  }

  private struct PhoneFileInspectorSheet: View {
    let session: MobileSession
    let item: SharedFileItem
    let onShare: () -> Void
    let onDelete: () -> Void
    let onChatReference: () -> Void

    @Environment(\.dismiss) private var dismiss
    private var model: AppModel { session.model }

    var body: some View {
      let displayItem = InterruptedTransferPresentation.safeDisplayFileItem(for: item)
      let fullSafeName = InterruptedTransferPresentation.sanitizeFullFileNameString(item.name)
      let safeKind = InterruptedTransferPresentation.safeKindDescription(
        for: item, fullSafeName: fullSafeName)
      NavigationStack {
        List {
          Section {
            VStack(spacing: 10) {
              SharedFileThumbnail(model: model, item: displayItem, size: 88)
              Text(fullSafeName)
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("phone-file-inspector-title")
              Text("\(safeKind) · \(item.formattedSize)")
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)

            if let attachment = item.attachment {
              PhoneSafeAttachmentDownload(
                model: model,
                attachment: attachment,
                displayName: fullSafeName
              )
            }
          }

          Section("Actions") {
            if item.isReady {
              Button {
                onShare()
              } label: {
                Label("Share in Messages / Agent / Team...", systemImage: "square.and.arrow.up")
              }
              .disabled(!session.manualAvailable || model.writing)
            }

            Button {
              copyToClipboard(item.referenceToken)
              model.showSuccess("Copied \(item.referenceToken) to clipboard.")
            } label: {
              Label("Copy \(item.referenceToken) Reference", systemImage: "doc.on.doc")
            }

            if model.actor?.founder == true {
              Button {
                onChatReference()
              } label: {
                Label("Reference in AI Chat", systemImage: "sparkles")
              }
            }

            if item.ownerID == model.actor?.id && !item.isDeleted {
              Button(role: .destructive) {
                onDelete()
              } label: {
                Label("Delete Stored Content", systemImage: "trash")
              }
              .disabled(!session.manualAvailable || model.writing)
              .accessibilityIdentifier("phone-file-inspector-delete")
            }
          }

          Section("Information") {
            LabeledContent("Kind", value: safeKind)
            LabeledContent("Size", value: item.formattedSize)
            LabeledContent(
              "Access",
              value: item.sharingLabel(actorID: model.actor?.id, nameFor: model.name(for:)))
            LabeledContent("Owner") { EntityLink(item.ownerID) }
            if !item.transferTo.isEmpty {
              LabeledContent("Recipient") { EntityLink(item.transferTo) }
            }
            if item.createdAt > 0 {
              PhoneTimestamp(seconds: item.createdAt, label: "Added")
            }
            LabeledContent("Reference") {
              Text(item.referenceToken)
                .font(.caption.monospaced())
                .textSelection(.enabled)
            }
          }

          Section {
            PhoneRecord(
              value: InterruptedTransferPresentation.redactedFileRecordForDisplay(item.raw),
              title: "Hash, version and provenance"
            )
          }
        }
        .navigationTitle("File Info")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
          }
        }
      }
    }
  }

  private struct PhoneSafeAttachmentDownload: View {
    let model: AppModel
    let attachment: FileAttachment
    let displayName: String
    @State private var local: URL?
    @State private var failure: String?
    @State private var downloading = false

    var body: some View {
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Label(
            displayName,
            systemImage: attachment.inlineVideo
              ? "film" : attachment.inlineImage ? "photo" : "paperclip"
          )
          .lineLimit(2)
          .truncationMode(.middle)
          Text(ByteCountFormatter.string(fromByteCount: attachment.size, countStyle: .file))
            .font(.caption)
            .foregroundStyle(.secondary)
          Spacer()
          if let local {
            ShareLink(item: local) {
              Label("Export copy", systemImage: "square.and.arrow.up")
            }
          } else {
            Button {
              downloading = true
              failure = nil
              Task {
                defer { downloading = false }
                do {
                  local = try await model.downloadFile(attachment)
                } catch {
                  failure = InterruptedTransferPresentation.sanitizeErrorText(
                    error.localizedDescription)
                }
              }
            } label: {
              Label(
                downloading ? "Downloading..." : "Download",
                systemImage: "arrow.down.circle"
              )
            }
            .disabled(downloading || !model.manualAvailable || model.writing || model.preview)
          }
        }
        if let failure {
          PhoneError(text: failure)
        }
      }
    }
  }
#endif
