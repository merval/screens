import SwiftUI
import UniformTypeIdentifiers

/// Brings songs and sermons in from ProPresenter, text, ChordPro and OpenLyrics,
/// pictures as slides (images, a folder or zip of them, a PDF), and
/// playlists exported from CueScreens.
enum Importer {
    struct Result {
        var added: [String] = []; var skipped: [String] = []; var failed: [String] = []
        var playlists: [String] = []
        var addedIDs: [UUID] = []
        var notes: [String] = []         // from playlist files: what to check before the service
    }

    /// Imports files and folders. A presentation whose name is already in the
    /// library is skipped, so importing twice never duplicates; a deck of
    /// pictures is numbered instead, since its name is only a guess.
    @MainActor
    static func run(_ urls: [URL]) async -> Result {
        let media = Store.shared.mediaDir
        let bundles = urls.filter { $0.pathExtension.lowercased() == LibraryBundle.fileExtension }
        let rest = urls.filter { $0.pathExtension.lowercased() != LibraryBundle.fileExtension }
        let found: [(URL, Swift.Result<Presentation, Error>, Bool)] = await Task.detached {
            var out: [(URL, Swift.Result<Presentation, Error>, Bool)] = []
            var loose: [URL] = []
            for url in rest {
                var isDir: ObjCBool = false
                FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
                let ext = url.pathExtension.lowercased()
                if isDir.boolValue && ext != "key" {
                    let pictures = ImageImport.images(in: url)
                    if !pictures.isEmpty && !ImageImport.hasPresentations(url) {
                        out.append((url, Swift.Result { try ImageImport.presentation(named: url.lastPathComponent, images: pictures, media: media) }, true))
                    } else {
                        out += ProPresenterImport.library(at: url).map { ($0.0, $0.1, false) }
                    }
                } else if ImageImport.isImage(url) {
                    loose.append(url)
                } else if ext == "pdf" {
                    out.append((url, Swift.Result { try ImageImport.pdf(url, media: media) }, true))
                } else if ext == "zip" {
                    out.append((url, Swift.Result {
                        let tmp = try ImageImport.unzip(url)
                        defer { try? FileManager.default.removeItem(at: tmp) }
                        let pictures = ImageImport.images(in: tmp)
                        guard !pictures.isEmpty else { throw ImportError.unsupported(url.lastPathComponent) }
                        return try ImageImport.presentation(named: url.deletingPathExtension().lastPathComponent, images: pictures, media: media)
                    }, true))
                } else {
                    out.append((url, Swift.Result { try TextImport.any(url: url) }, false))
                }
            }
            // Pictures dropped together are one deck.
            if !loose.isEmpty {
                let pictures = ImageImport.ordered(loose)
                out.append((pictures[0], Swift.Result { try ImageImport.presentation(named: ImageImport.name(for: pictures), images: pictures, media: media) }, true))
            }
            return out
        }.value

        var r = Result()
        let store = Store.shared
        var names = Set(store.presentations.map { $0.name.lowercased() })
        for (url, res, pictures) in found {
            switch res {
            case .success(var p):
                if names.contains(p.name.lowercased()) {
                    guard pictures else { r.skipped.append(p.name); continue }
                    p.name = LibraryBundle.unique(p.name, taken: names)
                }
                p.id = UUID()
                p.themeID = nil   // imports follow their type's theme
                store.update(p)
                names.insert(p.name.lowercased())
                r.added.append(p.name)
                r.addedIDs.append(p.id)
            case .failure(let e):
                r.failed.append("\(url.lastPathComponent): \(e.localizedDescription)")
            }
        }
        for url in bundles {
            do {
                let b = try LibraryBundle.importFile(url)
                r.playlists += b.playlists
                r.added += b.added
                r.skipped += b.reused
                r.failed += b.missing.map { "\(url.lastPathComponent): \($0) was missing" }
                r.notes += b.notes
            } catch {
                r.failed.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return r
    }

    /// One line for the operator: what came in.
    static func summary(_ r: Result) -> String {
        var parts: [String] = []
        if !r.playlists.isEmpty { parts.append("Added \(r.playlists.count == 1 ? "the playlist \(r.playlists[0])" : "\(r.playlists.count) playlists").") }
        parts.append("Added \(r.added.count). Skipped \(r.skipped.count) already in the library. \(r.failed.count) could not be read.")
        if !r.notes.isEmpty { parts.append("Check \(r.notes.count == 1 ? "one thing" : "\(r.notes.count) things") before the service.") }
        return parts.joined(separator: " ")
    }

    /// The libraries of the workspace ProPresenter has open; it was
    /// always the one named ProPresenter in older versions.
    static var proPresenterLibraries: URL { ProPresenterPlaylists.activeWorkspace.appendingPathComponent("Libraries") }
}

struct ImportSheet: View {
    private enum Source: String, CaseIterable {
        case files = "Presentations and files", services = "Planning Center", songs = "Song catalog", migration = "ProPresenter"
        var icon: String {
            switch self {
            case .files: "doc.on.doc"
            case .services: "calendar"
            case .songs: "music.note"
            case .migration: "arrow.right.square"
            }
        }
    }
    @Environment(\.dismiss) private var dismiss
    @State private var source = Source.files
    @State private var working = false
    @State private var result: Importer.Result?
    @State private var liveReport: String?
    @State private var targeted = false
    @State private var planning = false
    @State private var planningSongs = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Import into Screens").font(Signal.heading)
                Spacer()
                if working { ProgressView().controlSize(.small); Text("Importing…") }
                Button("Done") { dismiss() }.disabled(working)
            }.padding(20)
            Divider()
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Source.allCases, id: \.self) { item in
                        Button { source = item } label: {
                            Label(item.rawValue, systemImage: item.icon)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                                .background(source == item ? Signal.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 6))
                        }.buttonStyle(.plain).disabled(working)
                    }
                    Spacer()
                }.padding(12).frame(width: 210).background(Signal.surface)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(source.rawValue).font(.title2.bold())
                        sourceControls
                        if let result { report(result) }
                        if let liveReport { Text(liveReport).textSelection(.enabled) }
                    }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(width: 820, height: 580)
        .interactiveDismissDisabled(working)
        .screensSheet(isPresented: $planning) { PlanningCenterImport() }
        .screensSheet(isPresented: $planningSongs) { PlanningCenterSongsBrowser() }
    }

    @ViewBuilder private var sourceControls: some View {
        switch source {
        case .files:
            Text("Bring in a presentation, song file, PDF, or a set of images.")
                .foregroundStyle(.secondary)
            HStack {
                Button("Choose files…") { pick(folders: false) }
                Button("Choose folder…") { pick(folders: true) }
            }.disabled(working)
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(targeted ? Signal.accent : Signal.lineStrong, style: StrokeStyle(lineWidth: 2, dash: [6]))
                .overlay {
                    VStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.down").font(.title)
                        Text(working ? "Importing…" : "Drop files or folders here")
                        Text("Images are grouped into one presentation in filename order.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(height: 170)
                .dropDestination(for: URL.self) { urls, _ in
                    guard !working else { return false }
                    go(urls)
                    return true
                } isTargeted: { targeted = $0 }
            DisclosureGroup("Supported formats") {
                Text("ProPresenter 6 and 7, Keynote, PDF, images and image ZIPs, text, SongSelect exports, ChordPro, OpenLyrics, and Screens library bundles.")
                    .font(.callout).foregroundStyle(.secondary).padding(.top, 8)
            }
        case .services:
            Text("Choose a service type and upcoming plan. Screens imports the service order and matches songs with your library.")
                .foregroundStyle(.secondary)
            Button("Browse Planning Center plans…") { planning = true }
            Button("Browse Planning Center songs…") { planningSongs = true }
            Text("Connection setup is available in the plan browser. Reimporting a plan updates its existing service.")
                .font(.callout).foregroundStyle(.secondary)
        case .songs:
            Button("Browse Planning Center songs…") { planningSongs = true }
            Text("Import songs already in your church’s Planning Center library, including SongSelect lyrics and supported text attachments.")
                .font(.callout).foregroundStyle(.secondary)
            Divider()
            Text("Search the songs available through your PraiseCharts account.")
                .foregroundStyle(.secondary)
            PraiseChartsSearch()
        case .migration:
            Text("Import your exported files or use ProPresenter’s published network API to bring across playlists, timers, and messages.")
                .foregroundStyle(.secondary)
            Button("Choose exported files…") { pick(folders: false) }.disabled(working)
            Button("Choose library folder…") { pick(folders: true) }.disabled(working)
            Divider()
            Button("Import through network API…") {
                guard !working else { return }
                working = true
                result = nil
                liveReport = nil
                Task { @MainActor in
                    defer { working = false }
                    do { liveReport = try await ProPresenterLive.run().lines.joined(separator: "\n") }
                    catch { liveReport = error.localizedDescription }
                }
            }.disabled(working)
        }
    }

    private func report(_ result: Importer.Result) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            Text(Importer.summary(result)).font(.headline)
            reportGroup("Needs attention", result.failed + result.notes)
            reportGroup("Imported", result.added + result.playlists)
            reportGroup("Already in library", result.skipped)
        }.textSelection(.enabled)
    }

    @ViewBuilder private func reportGroup(_ title: String, _ entries: [String]) -> some View {
        if !entries.isEmpty {
            DisclosureGroup("\(title) (\(entries.count))") {
                ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                    Text(entry).font(.callout).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3)
                }
            }
        }
    }

    private func pick(folders: Bool) {
        guard !working else { return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = folders
        panel.canChooseFiles = !folders
        if panel.runModal() == .OK { go(panel.urls) }
    }

    private func go(_ urls: [URL]) {
        guard !working, !urls.isEmpty,
              UIState.shared.allows(.editLibrary) else { return }
        working = true
        result = nil
        liveReport = nil
        Task { @MainActor in
            defer { working = false }
            result = await Importer.run(urls)
        }
    }
}

/// PraiseCharts in the Import sheet: search, then import a song from its
/// lyrics, with chords when the church owns the chart.
struct PraiseChartsSearch: View {
    @State private var query = ""
    @State private var songs: [PraiseCharts.Song] = []
    @State private var status = ""
    @State private var busy: Int? = nil
    @State private var searching = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("PraiseCharts").font(Brand.font(13, .semibold))
            if !PraiseCharts.signedIn {
                Text("Sign in to PraiseCharts in Settings, General to search it here.").font(Brand.font(11)).foregroundStyle(Brand.dim)
            } else {
                HStack {
                    TextField("Song title and artist", text: $query).onSubmit(search)
                    Button("Search", action: search).disabled(query.trimmingCharacters(in: .whitespaces).isEmpty || searching)
                }
                if !songs.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(songs) { s in
                                HStack(alignment: .firstTextBaseline) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(s.title).font(Brand.font(12, .semibold))
                                        Text([s.artist, s.key.map { "key \($0)" }, s.bpm.isEmpty ? nil : "\(s.bpm) bpm",
                                              s.ownsChords ? "chords in your library" : "lyrics only"]
                                                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                            .font(Brand.font(11)).foregroundStyle(Brand.dim)
                                    }
                                    Spacer()
                                    Button(busy == s.id ? "Importing" : "Import") { importSong(s) }.disabled(busy != nil)
                                }
                            }
                        }
                    }.frame(maxHeight: 160)
                }
                if !status.isEmpty { Text(status).font(Brand.font(11)).foregroundStyle(Brand.dim).textSelection(.enabled) }
            }
        }
    }

    private func search() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        searching = true; status = "Searching"
        Task { @MainActor in
            do { songs = try await PraiseCharts.search(q); status = songs.isEmpty ? "Nothing on PraiseCharts for \(q)." : "" }
            catch { status = error.localizedDescription }
            searching = false
        }
    }

    private func importSong(_ s: PraiseCharts.Song) {
        busy = s.id
        Task { @MainActor in
            do {
                let r = try await PraiseCharts.importSong(s)
                status = "\(r.presentation.name): " + r.notes.joined(separator: ", ") + "."
            } catch { status = error.localizedDescription }
            busy = nil
        }
    }
}
