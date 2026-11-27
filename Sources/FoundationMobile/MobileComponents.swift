#if os(iOS)
  import FoundationCore
  import SwiftUI

  struct PhoneCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
      VStack(alignment: .leading, spacing: 14) { content }
        .frame(maxWidth: .infinity, alignment: .leading).padding(18)
        .background(.background, in: RoundedRectangle(cornerRadius: 14))
    }
  }

  struct PhoneActionRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var content: Content
    var body: some View {
      ViewThatFits(in: .horizontal) {
        if !typeSize.isAccessibilitySize { HStack { content } }
        VStack(alignment: .leading) { content }
      }
    }
  }

  struct PhoneValueStyle: LabeledContentStyle {
    @Environment(\.dynamicTypeSize) private var typeSize

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
      if typeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 4) {
          configuration.label.foregroundStyle(.secondary)
          configuration.content
        }.frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityElement(children: .combine)
      } else {
        LabeledContent(configuration).labeledContentStyle(.automatic)
      }
    }
  }

  struct PhoneIdentifiedRecords<Content: View>: View {
    let values: [JSONValue]
    let kind: ReadQuery.Kind
    @ViewBuilder let content: (JSONValue) -> Content
    var body: some View {
      switch Result(catching: { try PhoneRecordItem.identify(values, kind: kind) }) {
      case .success(let records):
        ForEach(records) { content($0.value) }
      case .failure(let error):
        PhoneError(text: error.localizedDescription)
      }
    }
  }

  struct PhoneResource<Content: View>: View {
    let state: ResourceState
    @ViewBuilder let content: (JSONValue) -> Content
    var body: some View {
      if let failure = state.failure {
        PhoneError(text: failure)
        if state.value != nil {
          Text("Showing saved data.").font(.caption).foregroundStyle(.secondary)
        }
      }
      if state.initialLoading { ProgressView("Loading").frame(maxWidth: .infinity) }
      ForEach(state.warnings, id: \.self) { Text($0).font(.footnote).foregroundStyle(.orange) }
      if let value = state.value {
        content(value)
      } else if !state.loading && state.failure == nil {
        Text("Not loaded.").foregroundStyle(.secondary)
      }
    }
  }

  struct PhoneError: View {
    let text: String
    var body: some View {
      Label(text, systemImage: "exclamationmark.triangle")
        .font(.callout).foregroundStyle(.red).textSelection(.enabled).padding(.vertical, 8)
    }
  }

  struct PhoneTimestamp: View {
    let seconds: Int64?
    let label: String
    var body: some View {
      if let seconds, seconds > 0 {
        let date = Date(timeIntervalSince1970: Double(seconds))
        Text(
          "\(label): \(date.formatted(date: .abbreviated, time: .standard)) \(TimeZone.current.abbreviation(for: date) ?? TimeZone.current.identifier)"
        ).font(.caption).foregroundStyle(.secondary)
          .accessibilityLabel("\(label), \(date.formatted(date: .complete, time: .standard))")
      } else {
        Text("\(label): not supplied").font(.caption).foregroundStyle(.secondary)
      }
    }
  }

  struct PhoneRecord: View {
    let value: JSONValue
    var title = "Technical details"
    var body: some View {
      DisclosureGroup(title) {
        Text(value.display).font(.system(.caption, design: .monospaced))
          .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
      }.font(.callout)
    }
  }

  struct PhoneAction: View {
    let title: String
    let symbol: String
    let session: MobileSession
    let request: EditorRequest
    private var allowed: Bool {
      session.manualAvailable
        || (session.foreground && request.kind == .messageRead
          && session.model.messageReadAvailable)
        || (session.foreground && request.kind == .signInRequest
          && session.model.founderAgentControlsAvailable)
        || (session.foreground && session.model.connected && session.model.actor?.founder == true
          && request.kind == .mode && request.basis?["mode"]?.string == "ai")
    }
    var body: some View {
      Button {
        session.model.editor = request
      } label: {
        Label(title, systemImage: symbol).frame(minWidth: 44, minHeight: 44)
      }
      .buttonStyle(.bordered).disabled(!allowed)
    }
  }

  struct PhonePager: View {
    let model: AppModel
    let query: ReadQuery
    var body: some View {
      if model.resource(query).nextCursor != nil {
        Button("Load more") { Task { await model.load(query, more: true) } }
          .frame(minHeight: 44).disabled(model.resource(query).loading)
      }
      if model.resource(query).newerAvailable {
        Button("New records - show latest") { Task { await model.load(query, reset: true) } }
          .frame(minHeight: 44)
      }
    }
  }

#endif
