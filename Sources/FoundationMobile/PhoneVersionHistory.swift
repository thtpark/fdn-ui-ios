import FoundationCore

struct MobileHistoryFilter: Equatable {
  var after = ""
  var through = ""
  var migrationsOnly = false

  func matching(_ history: FoundationVersionHistory) throws -> [FoundationVersionHistory.Entry] {
    try history.entries(after: after, through: through).reversed().filter {
      !migrationsOnly || $0.migrations?.isEmpty == false
    }
  }
}

#if os(iOS)
  import SwiftUI

  struct PhoneVersionHistory: View {
    let session: MobileSession
    @State private var useServer = false

    var body: some View {
      let connected = session.model.connected
      let query = ReadQuery(connected && useServer ? .serverHistory : .foundationHistory)
      List {
        Section {
          if connected {
            Picker("History source", selection: $useServer) {
              Text("On device").tag(false)
              Text("Server").tag(true)
            }
            .pickerStyle(.segmented)
          } else {
            Label("On device", systemImage: session.deviceCopy.symbolName)
          }
        } footer: {
          Text("Foundation’s source history includes unpublished changes.")
        }

        PhoneResource(state: session.model.resource(query)) { data in
          if let history = try? FoundationVersionHistory(data: data) {
            VersionList(history: history).id(query)
          } else {
            PhoneError(text: "This version history is incomplete. Pull down to refresh.")
          }
        }
      }
      .navigationTitle("Version history")
      .navigationBarTitleDisplayMode(.inline)
      .onChange(of: connected) { _, connected in
        if !connected { useServer = false }
      }
      .task(id: query) { await load(query) }
      .refreshable { await load(query) }
    }

    private func load(_ query: ReadQuery) async {
      if query.kind == .foundationHistory {
        await session.prepareOffline()
        guard !Task.isCancelled else { return }
        await session.model.loadOffline(query)
      } else {
        await session.model.load(query)
      }
    }
  }

  private struct VersionList: View {
    let history: FoundationVersionHistory
    @State private var filter = MobileHistoryFilter()

    var body: some View {
      Section {
        Picker("After", selection: $filter.after) {
          Text("Beginning").tag("")
          versions
        }
        .accessibilityIdentifier("history-start")
        Picker("Through", selection: $filter.through) {
          Text("Latest (\(history.to))").tag("")
          versions
        }
        .accessibilityIdentifier("history-end")
        Toggle("Only versions with migration notes", isOn: $filter.migrationsOnly)
      } header: {
        HStack {
          Text("Compare versions")
          Spacer()
          if filter != MobileHistoryFilter() {
            Button("Reset") { filter = MobileHistoryFilter() }
              .textCase(nil)
          }
        }
      }
      .pickerStyle(.navigationLink)

      if let matches = try? filter.matching(history) {
        if matches.isEmpty {
          ContentUnavailableView(
            filter.migrationsOnly ? "No migration notes in this range" : "No changes in this range",
            systemImage: "checkmark.circle")
        } else {
          Section("\(matches.count) \(matches.count == 1 ? "version" : "versions") · Newest first")
          {
            ForEach(matches) { entry in
              VersionRow(entry: entry)
            }
          }
        }
      } else {
        PhoneError(text: "Choose an ending version at or after the starting version.")
      }
    }

    private var versions: some View {
      ForEach(history.entries.reversed()) { entry in
        Text(entry.version).tag(entry.version)
      }
    }
  }

  private struct VersionRow: View {
    let entry: FoundationVersionHistory.Entry

    var body: some View {
      VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .firstTextBaseline) {
          Text(entry.version).font(.headline.monospacedDigit())
          Spacer()
          Text(entry.status.capitalized).font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        Text(entry.summary)
        if let notes = entry.migrations, !notes.isEmpty {
          Label("Migration notes", systemImage: "arrow.triangle.branch")
            .font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
          ForEach(notes.indices, id: \.self) { index in
            Text(notes[index]).font(.subheadline).foregroundStyle(.secondary)
          }
        }
      }
      .textSelection(.enabled)
      .padding(.vertical, 6)
    }
  }
#endif
