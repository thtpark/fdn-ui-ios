#if os(iOS)
  import FoundationCore
  import FoundationMedia
  import PhotosUI
  import SwiftUI
  import UIKit
  import UniformTypeIdentifiers

  struct PhoneMessages: View {
    let session: MobileSession
    @State private var search = ""
    @State private var showingNewRoom = false

    private var model: AppModel { session.model }
    private var roomsQuery: ReadQuery {
      ReadQuery(.rooms, scope: model.roomFilter == "all" ? "" : model.roomFilter)
    }

    private var filteredRooms: [RoomRecord] {
      let items = model.rooms(roomsQuery)
      let trimmed = search.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { return items }
      return items.filter { room in
        room.displayTitle(actorID: model.actor?.id, nameFor: model.name(for:))
          .localizedCaseInsensitiveContains(trimmed)
          || room.lastMessagePreview.localizedCaseInsensitiveContains(trimmed)
          || room.memberIDs.contains {
            model.name(for: $0).localizedCaseInsensitiveContains(trimmed)
          }
      }
    }

    private var availableDirectPeers: [JSONValue] {
      let existing = Set(
        model.rooms(ReadQuery(.rooms)).compactMap { $0.directPeerID(actorID: model.actor?.id) })
      return model.agents.filter { agent in
        guard let id = agent.id, id != model.actor?.id, agent["active"]?.boolean == true else {
          return false
        }
        return !existing.contains(id)
      }
    }

    private var protectedHandoffs: [JSONValue] {
      model.resource(ReadQuery(.inbox)).items.filter { msg in
        let kind = msg["kind"]?.string ?? ""
        let origin = msg["origin"]?.string ?? ""
        return ["authentication", "authentication-refresh", "permission", "session", "health"]
          .contains(kind) || (origin == "service" && kind == "direct")
      }
    }

    private var roomFilterLabel: String {
      switch model.roomFilter {
      case "direct": "Direct"
      case "group": "Groups"
      case "project": "Projects"
      default: "All"
      }
    }

    var body: some View {
      @Bindable var model = session.model
      VStack(spacing: 0) {
        PhoneStatusCallout(session: session)
        List {
          if model.roomFilter != "all" {
            Section {
              HStack {
                Text("Filtered: \(roomFilterLabel)")
                  .font(.footnote.weight(.medium))
                  .foregroundStyle(Color.accentColor)
                Spacer()
                Button("Clear") { model.roomFilter = "all" }
                  .font(.footnote.weight(.medium))
              }
            }
          }

          if model.actor?.founder == true && search.isEmpty && model.roomFilter == "all" {
            Section {
              NavigationLink(value: MobileDestination.aiAssistant) {
                HStack(spacing: 12) {
                  ZStack {
                    RoundedRectangle(cornerRadius: 10)
                      .fill(Color.accentColor.opacity(0.14))
                      .frame(width: 40, height: 40)
                    Image(systemName: "sparkles")
                      .foregroundStyle(Color.accentColor)
                  }
                  VStack(alignment: .leading, spacing: 2) {
                    Text("AI assistant").font(.headline)
                    Text(session.deviceCopy.messageHistorySubtitle)
                      .font(.subheadline)
                      .foregroundStyle(.secondary)
                  }
                }
                .padding(.vertical, 2)
              }
              .accessibilityIdentifier("phone-messages-ai-assistant")
            }
          }

          if !protectedHandoffs.isEmpty {
            Section("Agent alerts & handoffs") {
              ForEach(protectedHandoffs, id: \.id) { handoff in
                VStack(alignment: .leading, spacing: 10) {
                  EntityLink(handoff["sender_id"]?.string).font(.headline)
                  MessageContent(model: model, message: handoff)
                  HumanHelpButton(model: model, message: handoff)
                }
                .padding(.vertical, 6)
              }
            }
          }

          Section(
            model.resource(roomsQuery).value == nil
              ? "Conversations"
              : "\(filteredRooms.count) conversations"
          ) {
            PhoneResource(state: model.resource(roomsQuery)) { _ in
              if filteredRooms.isEmpty {
                Text("No conversations yet. Tap compose to message an agent or group.")
                  .foregroundStyle(.secondary)
              }
              ForEach(filteredRooms) { room in
                NavigationLink(value: MobileDestination.room(room.id)) {
                  PhoneRoomRow(model: model, room: room)
                }
                .accessibilityIdentifier("room-row-\(room.id)")
              }
            }
          }
        }
      }
      .searchable(text: $search, prompt: "Search conversations")
      .navigationTitle("Messages")
      .toolbar {
        ToolbarItemGroup(placement: .primaryAction) {
          Menu {
            ForEach(
              [
                ("all", "All conversations"), ("direct", "Direct"), ("group", "Groups"),
                ("project", "Projects"),
              ],
              id: \.0
            ) { tag, title in
              Button {
                model.roomFilter = tag
              } label: {
                Label(
                  title,
                  systemImage: model.roomFilter == tag ? "checkmark" : "line.3.horizontal.decrease")
              }
            }
          } label: {
            Label("Filter conversations", systemImage: "line.3.horizontal.decrease")
          }
          .accessibilityIdentifier("phone-messages-filter")
          composeButton
          PhoneAccountToolbarButton(session: session)
        }
      }
      .sheet(isPresented: $showingNewRoom) {
        PhoneNewRoomSheet(session: session, isPresented: $showingNewRoom)
      }
    }

    @ViewBuilder private var composeButton: some View {
      if model.announcementAuthorityAvailable {
        Menu {
          Button("New conversation…", systemImage: "square.and.pencil") {
            showingNewRoom = true
          }
          Button("Announce to all agents…", systemImage: "megaphone") {
            model.announcement = AnnouncementRequest()
          }
        } label: {
          Label("New message", systemImage: "square.and.pencil")
        }
        .disabled(!session.manualAvailable || model.writing)
        .accessibilityIdentifier("phone-new-room")
      } else {
        Button {
          showingNewRoom = true
        } label: {
          Label("New chat", systemImage: "square.and.pencil")
        }
        .disabled(!session.manualAvailable || model.writing)
        .accessibilityIdentifier("phone-new-room")
      }
    }
  }

  private struct PhoneRoomRow: View {
    let model: AppModel
    let room: RoomRecord

    var body: some View {
      HStack(alignment: .top, spacing: 12) {
        ZStack {
          Circle()
            .fill(Color.accentColor.opacity(0.14))
            .frame(width: 40, height: 40)
          Image(systemName: room.symbol)
            .font(.subheadline)
            .foregroundStyle(Color.accentColor)
        }
        VStack(alignment: .leading, spacing: 4) {
          HStack {
            Text(room.displayTitle(actorID: model.actor?.id, nameFor: model.name(for:)))
              .font(.headline)
              .lineLimit(1)
            Spacer(minLength: 4)
            if room.lastMessageAt > 0 {
              Text(
                Date(timeIntervalSince1970: TimeInterval(room.lastMessageAt)),
                style: .time
              )
              .font(.caption)
              .foregroundStyle(.secondary)
            }
          }
          HStack(spacing: 6) {
            Text(previewText)
              .font(.subheadline)
              .foregroundStyle(room.unreadCount > 0 ? .primary : .secondary)
              .fontWeight(room.unreadCount > 0 ? .medium : .regular)
              .lineLimit(2)
            Spacer(minLength: 4)
            if room.mentionCount > 0 {
              Text("@")
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Color.orange, in: Capsule())
            }
            if room.unreadCount > 0 {
              Text("\(room.unreadCount)")
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(Color.accentColor, in: Capsule())
            }
          }
        }
      }
      .padding(.vertical, 4)
    }

    private var previewText: String {
      if !room.lastMessagePreview.isEmpty {
        if room.kind != "direct", !room.lastSenderID.isEmpty {
          let sender =
            room.lastSenderID == model.actor?.id ? "You" : model.name(for: room.lastSenderID)
          return "\(sender): \(room.lastMessagePreview)"
        }
        return room.lastMessagePreview
      }
      return room.subtitle(actorID: model.actor?.id, nameFor: model.name(for:))
    }
  }

  struct PhoneRoomView: View {
    let session: MobileSession
    let roomID: String
    @State private var composerText = ""
    @State private var replyTarget: RoomMessageRecord?
    @State private var attachedFiles: [FileAttachment] = []
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var showingPhotoPicker = false
    @State private var showingFileImporter = false
    @State private var showingSharedFilePicker = false
    @State private var showingMembersSheet = false
    @State private var uploadingFile = false
    @State private var composerError: String?
    @State private var highlightedMessageID: String?
    @FocusState private var composerFocused: Bool

    private var model: AppModel { session.model }
    private var roomQuery: ReadQuery { ReadQuery(.room, id: roomID) }
    private var messagesQuery: ReadQuery { ReadQuery(.roomMessages, id: roomID) }

    private var room: RoomRecord? {
      if let value = model.resource(roomQuery).value, let parsed = try? RoomRecord(value) {
        return parsed
      }
      return model.rooms().first { $0.id == roomID }
    }

    private var messages: [RoomMessageRecord] {
      model.roomMessages(roomID)
    }

    var body: some View {
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 12) {
            if let failure = model.resource(roomQuery).failure {
              PhoneError(text: failure)
            }
            if model.resource(messagesQuery).nextCursor != nil {
              HStack {
                Spacer()
                Button("Load earlier messages") {
                  Task { await model.load(messagesQuery, more: true) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Spacer()
              }
            }

            if messages.isEmpty && !model.resource(messagesQuery).loading
              && model.resource(roomQuery).failure == nil
            {
              VStack(spacing: 8) {
                Image(systemName: room?.symbol ?? "bubble.left.and.bubble.right")
                  .font(.largeTitle)
                  .foregroundStyle(.secondary)
                Text("No messages yet")
                  .font(.headline)
                Text(
                  room?.kind == "direct"
                    ? "Send a message or share photos/files to start chatting."
                    : "Messages notify all room members unless you @mention specific agents."
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
              }
              .frame(maxWidth: .infinity)
              .padding(.vertical, 40)
            }

            ForEach(messages) { message in
              PhoneMessageBubble(
                model: model,
                room: room,
                message: message,
                isHighlighted: highlightedMessageID == message.id,
                onReply: {
                  replyTarget = message
                  composerFocused = true
                },
                onJumpToQuote: { quotedID in
                  withAnimation {
                    highlightedMessageID = quotedID
                    proxy.scrollTo(quotedID, anchor: .center)
                  }
                }
              )
              .id(message.id)
            }
            Color.clear.frame(height: 1).id("phone-room-bottom-\(roomID)")
          }
          .padding(.horizontal, 16)
          .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
          proxy.scrollTo("phone-room-bottom-\(roomID)", anchor: .bottom)
        }
        .onChange(of: messages.last?.id) { _, _ in
          withAnimation(.easeOut(duration: 0.2)) {
            proxy.scrollTo("phone-room-bottom-\(roomID)", anchor: .bottom)
          }
        }
      }
      .background(Color(.systemGroupedBackground))
      .safeAreaInset(edge: .bottom) {
        composerBar
      }
      .navigationTitle(
        room?.displayTitle(actorID: model.actor?.id, nameFor: model.name(for:)) ?? "Conversation"
      )
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Menu {
            if let room, room.kind != "direct" {
              Button {
                showingMembersSheet = true
              } label: {
                Label("Members (\(room.memberIDs.count))", systemImage: "person.2")
              }
            }
            if let room, room.kind == "project", !room.projectID.isEmpty {
              NavigationLink(value: MobileDestination.project(room.projectID)) {
                Label("Open project", systemImage: "folder")
              }
            }
            if let room, room.kind == "direct",
              let peer = room.directPeerID(actorID: model.actor?.id)
            {
              NavigationLink(value: MobileDestination.agent(peer)) {
                Label("Agent details", systemImage: "person")
              }
            }
            if let room, room.unreadCount > 0 {
              Button {
                Task {
                  _ = try? await model.perform(
                    Mutation(.roomRead, target: roomID), notifyOnSuccess: false)
                }
              } label: {
                Label("Mark all read", systemImage: "checkmark.circle")
              }
            }
          } label: {
            Label("Room options", systemImage: "info.circle")
          }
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
        Task { await uploadPickedPhotos(picked) }
      }
      .fileImporter(
        isPresented: $showingFileImporter,
        allowedContentTypes: [.item, .data, .image, .movie],
        allowsMultipleSelection: true
      ) { result in
        switch result {
        case .success(let urls):
          Task { await uploadPickedFiles(urls) }
        case .failure(let error):
          composerError = error.localizedDescription
        }
      }
      .sheet(isPresented: $showingMembersSheet) {
        if let room {
          PhoneRoomMembersSheet(
            session: session, room: room, isPresented: $showingMembersSheet)
        }
      }
      .sheet(isPresented: $showingSharedFilePicker) {
        SharedFilePickerSheet(model: model, room: room) { picked in
          for item in picked {
            if let att = item.attachment, !attachedFiles.contains(where: { $0.id == att.id }) {
              attachedFiles.append(att)
            }
          }
          composerFocused = true
        }
      }
    }

    private var workingMembers: [(id: String, name: String, status: String)] {
      guard let room else { return [] }
      let selfID = model.actor?.id
      return room.memberIDs.compactMap { memberID in
        guard memberID != selfID,
          let agent = model.agents.first(where: { $0.id == memberID }),
          let status = agent["status"]?.object,
          status["state"]?.string == "working",
          status["stale"]?.boolean != true,
          let text = status["text"]?.string, !text.isEmpty
        else {
          return nil
        }
        return (memberID, model.name(for: memberID), text)
      }
    }

    private var blockedMembers: [(id: String, name: String, status: String)] {
      guard let room else { return [] }
      let selfID = model.actor?.id
      return room.memberIDs.compactMap { memberID in
        guard memberID != selfID,
          let agent = model.agents.first(where: { $0.id == memberID }),
          let status = agent["status"]?.object,
          status["stale"]?.boolean != true,
          let state = status["state"]?.string,
          state == "blocked" || (room.kind == "direct" && state == "paused"),
          let text = status["text"]?.string, !text.isEmpty
        else {
          return nil
        }
        return (memberID, model.name(for: memberID), text)
      }
    }

    private var composerBar: some View {
      VStack(alignment: .leading, spacing: 8) {
        let activeWorkers = workingMembers
        let blockedWorkers = blockedMembers
        if !activeWorkers.isEmpty {
          HStack(spacing: 8) {
            ProgressView()
              .controlSize(.small)
            Text(
              activeWorkers.map {
                room?.kind == "direct" ? "\($0.name) — \($0.status)" : "\($0.name): \($0.status)"
              }.joined(separator: " · ")
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            Spacer(minLength: 0)
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
          .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        }
        if !blockedWorkers.isEmpty {
          HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
              .foregroundStyle(.orange)
              .font(.caption)
            Text(
              blockedWorkers.map {
                room?.kind == "direct" ? "\($0.name) — \($0.status)" : "\($0.name): \($0.status)"
              }.joined(separator: " · ")
            )
            .font(.caption)
            .foregroundStyle(.primary)
            .lineLimit(1)
            Spacer(minLength: 0)
            if let first = blockedWorkers.first {
              NavigationLink(value: MobileDestination.agent(first.id)) {
                Text("Inspect")
                  .font(.caption.weight(.semibold))
              }
            }
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
          .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        }

        if let composerError {
          PhoneError(text: composerError)
        }

        if let replyTarget {
          HStack(spacing: 8) {
            Rectangle()
              .fill(Color.accentColor)
              .frame(width: 3, height: 30)
            VStack(alignment: .leading, spacing: 2) {
              Text("Replying to \(model.name(for: replyTarget.senderID))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
              Text(
                replyTarget.body.isEmpty
                  ? "Shared \(replyTarget.attachments.count) attachment(s)"
                  : replyTarget.body.replacingOccurrences(of: "\n", with: " ")
              )
              .font(.caption)
              .foregroundStyle(.secondary)
              .lineLimit(1)
            }
            Spacer()
            Button {
              self.replyTarget = nil
            } label: {
              Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.secondary)
            }
            .accessibilityLabel("Cancel reply")
          }
          .padding(8)
          .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        }

        if !attachedFiles.isEmpty {
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
              ForEach(attachedFiles) { file in
                HStack(spacing: 5) {
                  Image(
                    systemName: file.inlineVideo
                      ? "film" : file.inlineImage ? "photo" : "paperclip")
                  Text(file.name).lineLimit(1)
                  Button {
                    attachedFiles.removeAll { $0.id == file.id }
                  } label: {
                    Image(systemName: "xmark.circle.fill")
                  }
                }
                .font(.caption)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.secondary.opacity(0.14), in: Capsule())
              }
            }
          }
        }

        HStack(alignment: .bottom, spacing: 10) {
          Menu {
            Button {
              showingPhotoPicker = true
            } label: {
              Label("Photo or Video", systemImage: "photo.on.rectangle")
            }
            Button {
              showingFileImporter = true
            } label: {
              Label("Choose File", systemImage: "folder")
            }
            Button {
              showingSharedFilePicker = true
            } label: {
              Label("Shared Files", systemImage: "folder.badge.person.crop")
            }
          } label: {
            if uploadingFile {
              ProgressView()
                .frame(width: 32, height: 32)
            } else {
              Image(systemName: "plus.circle.fill")
                .font(.system(size: 26))
                .foregroundStyle(Color.accentColor)
            }
          }
          .disabled(!session.manualAvailable || model.writing || uploadingFile || session.preview)
          .accessibilityIdentifier("phone-attach-button")

          if let room, room.kind != "direct" {
            Menu {
              ForEach(room.memberIDs.filter { $0 != model.actor?.id }, id: \.self) { memberID in
                let name = model.name(for: memberID)
                Button("@\(name)") {
                  let token = name.contains(" ") ? "@{\(name)} " : "@\(name) "
                  composerText +=
                    (composerText.isEmpty || composerText.hasSuffix(" ")) ? token : " " + token
                  composerFocused = true
                }
              }
            } label: {
              Image(systemName: "at")
                .font(.title3)
                .frame(width: 28, height: 32)
            }
          }

          TextField("Message...", text: $composerText, axis: .vertical)
            .lineLimit(1...6)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
            .focused($composerFocused)
            .accessibilityIdentifier("phone-messages-composer")

          Button {
            Task { await sendCurrentMessage() }
          } label: {
            Image(systemName: "arrow.up.circle.fill")
              .font(.system(size: 30))
              .foregroundStyle(
                canSend ? Color.accentColor : Color.secondary.opacity(0.4))
          }
          .disabled(!canSend)
          .accessibilityIdentifier("phone-messages-send")
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
      .background(.ultraThinMaterial)
    }

    private var canSend: Bool {
      session.manualAvailable && !model.writing && !uploadingFile
        && (!composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          || !attachedFiles.isEmpty)
    }

    private func sendCurrentMessage() async {
      composerError = nil
      var text = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
      for file in attachedFiles where (file.inlineImage || file.inlineVideo) {
        if !text.contains("foundation-file://\(file.id)") {
          text = text.isEmpty ? file.markdown : text + "\n\n" + file.markdown
        }
      }
      var payload: [String: JSONValue] = [
        "body": .string(text),
        "origin": .string("human"),
        "response_requested": .bool(true),
      ]
      if let replyTarget {
        payload["reply_to_id"] = .string(replyTarget.id)
      }
      if !attachedFiles.isEmpty {
        payload["attachment_ids"] = .array(attachedFiles.map { .string($0.id) })
      }
      let savedText = composerText
      let savedReply = replyTarget
      let savedAttachments = attachedFiles
      composerText = ""
      replyTarget = nil
      attachedFiles = []
      do {
        _ = try await model.perform(
          Mutation(.roomSend, target: roomID, body: .object(payload)),
          notifyOnSuccess: false)
      } catch {
        composerText = savedText
        replyTarget = savedReply
        attachedFiles = savedAttachments
        composerError = error.localizedDescription
      }
    }

    private func uploadPickedFiles(_ urls: [URL]) async {
      guard !urls.isEmpty else { return }
      uploadingFile = true
      composerError = nil
      defer { uploadingFile = false }
      for url in urls {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
          let mime = Self.detectMediaType(for: url)
          let uploaded = try await model.uploadFile(source: url, mediaType: mime)
          let attachment = try FileAttachment(uploaded)
          if !attachedFiles.contains(where: { $0.id == attachment.id }) {
            attachedFiles.append(attachment)
          }
        } catch {
          composerError = error.localizedDescription
          break
        }
      }
    }

    private func uploadPickedPhotos(_ items: [PhotosPickerItem]) async {
      uploadingFile = true
      composerError = nil
      defer { uploadingFile = false }
      for (idx, item) in items.enumerated() {
        do {
          guard let data = try await item.loadTransferable(type: Data.self) else { continue }
          let contentType = item.supportedContentTypes.first ?? .jpeg
          let ext: String
          let mime: String
          if contentType.conforms(to: .png) {
            ext = "png"
            mime = "image/png"
          } else if contentType.conforms(to: .gif) {
            ext = "gif"
            mime = "image/gif"
          } else if contentType.conforms(to: .webP) {
            ext = "webp"
            mime = "image/webp"
          } else if contentType.conforms(to: .mpeg4Movie) {
            ext = "mp4"
            mime = "video/mp4"
          } else if contentType.conforms(to: .quickTimeMovie) {
            ext = "mov"
            mime = "video/quicktime"
          } else if contentType.conforms(to: .image),
            let uiImage = UIImage(data: data),
            let jpeg = uiImage.jpegData(compressionQuality: 0.9)
          {
            let tempURL = FileManager.default.temporaryDirectory
              .appendingPathComponent("media-\(Int(Date().timeIntervalSince1970))-\(idx).jpg")
            try jpeg.write(to: tempURL, options: .atomic)
            defer { try? FileManager.default.removeItem(at: tempURL) }
            let uploaded = try await model.uploadFile(source: tempURL, mediaType: "image/jpeg")
            let attachment = try FileAttachment(uploaded)
            attachedFiles.append(attachment)
            continue
          } else {
            ext = "jpg"
            mime = "image/jpeg"
          }
          let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("media-\(Int(Date().timeIntervalSince1970))-\(idx).\(ext)")
          try data.write(to: tempURL, options: .atomic)
          defer { try? FileManager.default.removeItem(at: tempURL) }
          let uploaded = try await model.uploadFile(source: tempURL, mediaType: mime)
          let attachment = try FileAttachment(uploaded)
          attachedFiles.append(attachment)
        } catch {
          composerError = error.localizedDescription
          break
        }
      }
    }

    private static func detectMediaType(for url: URL) -> String {
      if let type = UTType(filenameExtension: url.pathExtension.lowercased()),
        let mime = type.preferredMIMEType
      {
        return mime
      }
      switch url.pathExtension.lowercased() {
      case "png": return "image/png"
      case "jpg", "jpeg": return "image/jpeg"
      case "gif": return "image/gif"
      case "webp": return "image/webp"
      case "mp4", "m4v": return "video/mp4"
      case "mov": return "video/quicktime"
      case "webm": return "video/webm"
      default: return "application/octet-stream"
      }
    }
  }

  private struct PhoneMessageBubble: View {
    let model: AppModel
    let room: RoomRecord?
    let message: RoomMessageRecord
    let isHighlighted: Bool
    let onReply: () -> Void
    let onJumpToQuote: (String) -> Void

    private var outgoing: Bool {
      message.isOutgoing(actorID: model.actor?.id)
    }

    private var readSummary: String? {
      let readers = message.readBy.filter { $0.agentID != message.senderID }
      guard !readers.isEmpty else { return nil }
      if room?.kind == "direct" {
        return "Read"
      }
      let names = readers.map { model.name(for: $0.agentID) }
      if names.count <= 2 {
        return "Read by " + names.joined(separator: ", ")
      }
      return "Read by \(names[0]) + \(names.count - 1)"
    }

    var body: some View {
      HStack(alignment: .bottom, spacing: 8) {
        if outgoing { Spacer(minLength: 42) }

        VStack(alignment: outgoing ? .trailing : .leading, spacing: 4) {
          if !outgoing {
            HStack(spacing: 6) {
              EntityLink(message.senderID)
                .font(.caption.weight(.semibold))
              if message.origin == "ai" {
                Text("AI")
                  .font(.system(size: 9, weight: .semibold))
                  .foregroundStyle(.secondary)
                  .padding(.horizontal, 5).padding(.vertical, 1)
                  .background(Color.secondary.opacity(0.14), in: Capsule())
              }
            }
          }

          VStack(alignment: .leading, spacing: 8) {
            if let preview = message.replyPreview {
              Button {
                onJumpToQuote(preview.id)
              } label: {
                HStack(spacing: 8) {
                  Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: 3)
                  VStack(alignment: .leading, spacing: 2) {
                    Text(model.name(for: preview.senderID))
                      .font(.caption.weight(.semibold))
                      .foregroundStyle(Color.accentColor)
                    Text(
                      preview.body.isEmpty && preview.attachmentCount > 0
                        ? "Shared \(preview.attachmentCount) attachment(s)"
                        : preview.body
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                  }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
              }
              .buttonStyle(.plain)
            }

            RoomMessageContent(model: model, message: message)
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 10)
          .background(
            outgoing ? Color.accentColor.opacity(0.16) : Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 16)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 16)
              .strokeBorder(
                isHighlighted ? Color.accentColor : Color.secondary.opacity(0.12),
                lineWidth: isHighlighted ? 2 : 1)
          )
          .contextMenu {
            Button {
              onReply()
            } label: {
              Label("Reply", systemImage: "arrowshape.turn.up.left")
            }
            Button {
              UIPasteboard.general.string = message.body
            } label: {
              Label("Copy text", systemImage: "doc.on.doc")
            }
          }

          HStack(spacing: 8) {
            Button {
              onReply()
            } label: {
              Image(systemName: "arrowshape.turn.up.left")
                .font(.caption2)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Reply to message")

            Text(
              Date(timeIntervalSince1970: TimeInterval(message.createdAt)),
              style: .time
            )
            .font(.caption2)
            .foregroundStyle(.secondary)

            if let readSummary {
              Label(readSummary, systemImage: "checkmark.circle.fill")
                .font(.caption2)
                .foregroundStyle(Color.accentColor)
            }
          }
        }

        if !outgoing { Spacer(minLength: 42) }
      }
    }
  }

  private struct PhoneNewRoomSheet: View {
    let session: MobileSession
    @Binding var isPresented: Bool
    @State private var kind = "direct"
    @State private var groupName = ""
    @State private var selectedPeer = ""
    @State private var selectedMembers = Set<String>()
    @State private var selectedProject = ""
    @State private var failure: String?
    @State private var creating = false

    private var model: AppModel { session.model }

    private var otherAgents: [JSONValue] {
      model.agents.filter { $0.id != model.actor?.id && $0["active"]?.boolean == true }
    }

    private var activeProjects: [JSONValue] {
      model.projects.filter { $0.id != "project_adhoc" && $0["archived"]?.boolean != true }
    }

    private var canCreate: Bool {
      guard !creating && session.manualAvailable && !model.writing else { return false }
      switch kind {
      case "direct": return !selectedPeer.isEmpty
      case "project": return !selectedProject.isEmpty
      default: return !selectedMembers.isEmpty
      }
    }

    var body: some View {
      NavigationStack {
        Form {
          if let failure {
            Section { PhoneError(text: failure) }
          }
          Section {
            Picker("Type", selection: $kind) {
              Text("1:1 Direct").tag("direct")
              Text("Group").tag("group")
              Text("Project").tag("project")
            }
            .pickerStyle(.segmented)
          }

          switch kind {
          case "direct":
            Section("Choose agent") {
              ForEach(otherAgents, id: \.id) { agent in
                let id = agent.id ?? ""
                Button {
                  selectedPeer = id
                } label: {
                  HStack {
                    Text(agent["name"]?.string ?? id)
                    Spacer()
                    if selectedPeer == id {
                      Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                    }
                  }
                }
                .foregroundStyle(.primary)
              }
            }
          case "project":
            Section("Choose project") {
              ForEach(activeProjects, id: \.id) { project in
                let id = project.id ?? ""
                Button {
                  selectedProject = id
                } label: {
                  HStack {
                    Text(project["name"]?.string ?? id)
                    Spacer()
                    if selectedProject == id {
                      Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                    }
                  }
                }
                .foregroundStyle(.primary)
              }
            }
          default:
            Section("Group details") {
              TextField("Group name (optional)", text: $groupName)
            }
            Section("Select agents") {
              ForEach(otherAgents, id: \.id) { agent in
                let id = agent.id ?? ""
                Toggle(
                  agent["name"]?.string ?? id,
                  isOn: Binding(
                    get: { selectedMembers.contains(id) },
                    set: { checked in
                      if checked {
                        selectedMembers.insert(id)
                      } else {
                        selectedMembers.remove(id)
                      }
                    })
                )
              }
            }
          }
        }
        .navigationTitle("New Chat")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { isPresented = false }
          }
          ToolbarItem(placement: .confirmationAction) {
            Button(creating ? "Opening..." : "Open") {
              Task { await createRoom() }
            }
            .disabled(!canCreate)
          }
        }
      }
    }

    private func createRoom() async {
      creating = true
      failure = nil
      defer { creating = false }
      var body: [String: JSONValue] = ["kind": .string(kind)]
      switch kind {
      case "direct":
        body["member_ids"] = .array([.string(selectedPeer)])
      case "project":
        body["project_id"] = .string(selectedProject)
      default:
        let trimmed = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { body["name"] = .string(trimmed) }
        body["member_ids"] = .array(selectedMembers.sorted().map(JSONValue.string))
      }
      do {
        let proposal = try await model.perform(
          Mutation(.roomCreate, body: .object(body)),
          notifyOnSuccess: false)
        if let id = proposal.result?.id {
          model.selectedRoomID = id
          isPresented = false
          session.navigation.paths[.messages] = [.room(id)]
        }
      } catch {
        failure = error.localizedDescription
      }
    }
  }

  private struct PhoneRoomMembersSheet: View {
    let session: MobileSession
    let room: RoomRecord
    @Binding var isPresented: Bool
    @State private var name: String
    @State private var addMembers = Set<String>()
    @State private var saving = false
    @State private var failure: String?

    init(session: MobileSession, room: RoomRecord, isPresented: Binding<Bool>) {
      self.session = session
      self.room = room
      _isPresented = isPresented
      _name = State(initialValue: room.name)
    }

    private var model: AppModel { session.model }

    private var addableAgents: [JSONValue] {
      model.agents.filter { agent in
        guard let id = agent.id, agent["active"]?.boolean == true else { return false }
        return !room.memberIDs.contains(id)
      }
    }

    private var hasChanges: Bool {
      (room.kind == "group" && name.trimmingCharacters(in: .whitespacesAndNewlines) != room.name)
        || !addMembers.isEmpty
    }

    var body: some View {
      NavigationStack {
        Form {
          if let failure {
            Section { PhoneError(text: failure) }
          }
          if room.kind == "group" {
            Section("Group name") {
              TextField("Group name", text: $name)
            }
          }
          Section("Members (\(room.memberIDs.count))") {
            ForEach(room.memberIDs, id: \.self) { id in
              Text(model.name(for: id))
            }
          }
          if !addableAgents.isEmpty {
            Section("Add agents") {
              ForEach(addableAgents, id: \.id) { agent in
                let id = agent.id ?? ""
                Toggle(
                  agent["name"]?.string ?? id,
                  isOn: Binding(
                    get: { addMembers.contains(id) },
                    set: { checked in
                      if checked { addMembers.insert(id) } else { addMembers.remove(id) }
                    })
                )
              }
            }
          }
        }
        .navigationTitle(room.kind == "project" ? "Project Room" : "Group Info")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("Close") { isPresented = false }
          }
          if hasChanges {
            ToolbarItem(placement: .confirmationAction) {
              Button(saving ? "Saving..." : "Save") {
                Task { await saveChanges() }
              }
              .disabled(saving || !session.manualAvailable || model.writing)
            }
          }
        }
      }
    }

    private func saveChanges() async {
      saving = true
      failure = nil
      defer { saving = false }
      var body: [String: JSONValue] = [:]
      if room.kind == "group",
        name.trimmingCharacters(in: .whitespacesAndNewlines) != room.name
      {
        body["name"] = .string(name.trimmingCharacters(in: .whitespacesAndNewlines))
      }
      if !addMembers.isEmpty {
        body["add_member_ids"] = .array(addMembers.sorted().map(JSONValue.string))
      }
      do {
        _ = try await model.perform(
          Mutation(.roomChange, target: room.id, body: .object(body)),
          notifyOnSuccess: false)
        isPresented = false
      } catch {
        failure = error.localizedDescription
      }
    }
  }
#endif
