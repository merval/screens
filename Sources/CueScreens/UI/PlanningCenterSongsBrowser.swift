import SwiftUI

@MainActor
struct PlanningCenterSongsBrowser: View {
    @Environment(\.dismiss) private var dismiss
    @State private var songs: [PlanningCenter.LibrarySong] = []
    @State private var selected = Set<String>()
    @State private var query = ""
    @State private var loaded = false
    @State private var task: Task<Void, Never>?
    @State private var progress = ""
    @State private var errorMessage: String?
    @State private var report: PlanningCenter.SongLibraryReport?

    private var visibleSongs: [PlanningCenter.LibrarySong] { songs.filter { $0.matches(query) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Import Planning Center songs").font(Signal.heading)
            Text("Browse your church’s song library, including songs already imported from SongSelect. No service plan is required. Existing songs in Screens are kept.")
                .font(.callout).foregroundStyle(.secondary)
            if !PlanningCenter.signedIn {
                Form { Section("Planning Center") { PlanningCenterSettings() } }.frame(height: 180)
            }
            HStack {
                Button(loaded ? "Reload songs" : "Load songs", action: load).disabled(task != nil)
                if task != nil { ProgressView().controlSize(.small) }
                Text(progress).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            TextField("Search by title, author, or CCLI number", text: $query)
                .textFieldStyle(.roundedBorder).disabled(task != nil)
            HStack {
                Text("\(visibleSongs.count) songs · \(selected.count) selected").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Select all matches") {
                    selected.formUnion(visibleSongs.filter { PlanningCenter.existingLibrarySong($0) == nil }.map(\.id))
                }.disabled(task != nil || visibleSongs.isEmpty)
                Button("Clear selection") { selected.removeAll() }.disabled(task != nil || selected.isEmpty)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if loaded && visibleSongs.isEmpty {
                        Text(songs.isEmpty ? "No active songs in this Planning Center library." : "No songs match your search.")
                            .foregroundStyle(.secondary).padding(.vertical)
                    }
                    ForEach(visibleSongs) { song in
                        let exists = PlanningCenter.existingLibrarySong(song) != nil
                        Toggle(isOn: Binding(get: { selected.contains(song.id) }, set: { value in
                            if value { selected.insert(song.id) } else { selected.remove(song.id) }
                        })) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title).font(.body.weight(.medium))
                                    Text([song.author, song.ccliNumber.isEmpty ? "" : "CCLI #\(song.ccliNumber)"]
                                        .filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if exists { Text("In library").font(.caption).foregroundStyle(.secondary) }
                            }
                        }.toggleStyle(.checkbox).disabled(task != nil || exists)
                    }
                }.padding(8)
            }.frame(minHeight: 120, maxHeight: .infinity)
                .background(Signal.surface, in: RoundedRectangle(cornerRadius: 8))
            if let report {
                Text(report.summary).font(.callout.weight(.medium))
                ScrollView {
                    Text((report.failed + report.skipped.map { "Kept existing: " + $0 } + report.notes).joined(separator: "\n"))
                        .font(.caption).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }.frame(maxHeight: 110)
            }
            if let errorMessage { Text(errorMessage).foregroundStyle(Signal.warning).font(.callout).textSelection(.enabled) }
            HStack {
                Button(task == nil ? "Done" : "Cancel") {
                    if let task { task.cancel() } else { dismiss() }
                }
                Spacer()
                Button("Import selected (\(selected.count))", action: importSelected)
                    .disabled(task != nil || selected.isEmpty)
            }
        }
        .padding(20).frame(width: 680, height: PlanningCenter.signedIn ? 650 : 820)
        .interactiveDismissDisabled(task != nil)
        .onAppear { if PlanningCenter.signedIn { load() } }
        .onDisappear { task?.cancel() }
    }

    private func load() {
        guard task == nil else { return }
        errorMessage = nil
        progress = "Loading songs…"
        task = Task { @MainActor in
            defer { task = nil; progress = "" }
            do {
                let result = try await PlanningCenter.librarySongs(progress: { progress = "Loaded \($0) songs…" })
                try Task.checkCancellation()
                songs = result
                selected.removeAll()
                loaded = true
                report = nil
            } catch is CancellationError { errorMessage = "Loading cancelled." }
            catch { errorMessage = error.localizedDescription }
        }
    }

    private func importSelected() {
        guard task == nil, UIState.shared.allows(.editLibrary) else { return }
        let ids = songs.filter { selected.contains($0.id) }.map(\.id)
        errorMessage = nil
        report = nil
        task = Task { @MainActor in
            defer {
                task = nil
                progress = ""
                selected = selected.filter { id in songs.first(where: { $0.id == id }).map { PlanningCenter.existingLibrarySong($0) == nil } ?? false }
            }
            do { report = try await PlanningCenter.importLibrarySongs(ids: ids, progress: { progress = $0 }) }
            catch is CancellationError { errorMessage = "Import cancelled. Songs already imported remain in your library." }
            catch { errorMessage = error.localizedDescription }
        }
    }
}
