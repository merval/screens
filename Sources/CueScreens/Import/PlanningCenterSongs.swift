import Foundation

extension PlanningCenter {
    struct LibrarySong: Identifiable {
        var id: String
        var title: String
        var author: String
        var ccliNumber: String

        func matches(_ query: String) -> Bool {
            let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty || [title, author, ccliNumber].contains { $0.localizedCaseInsensitiveContains(text) }
        }
    }

    struct SongLibraryReport {
        var added: [String] = []
        var skipped: [String] = []
        var failed: [String] = []
        var notes: [String] = []
        var summary: String { "Imported \(added.count). Already in library: \(skipped.count). Needs attention: \(failed.count)." }
    }

    // Only the connected organization's stored songs and arrangements are read, not SongSelect's catalog.
    // https://api.planningcenteronline.com/docs/apps/services/versions/2018-11-01/vertices/song
    // https://api.planningcenteronline.com/docs/apps/services/versions/2018-11-01/vertices/arrangement
    static func librarySongs(api: (String, String) async throws -> [String: Any] = request,
                             progress: (Int) -> Void = { _ in }) async throws -> [LibrarySong] {
        var songs: [LibrarySong] = []
        var seen = Set<String>()
        var next: String? = "/services/v2/songs?order=title&per_page=100&where[hidden]=false"
        var pages = Set<String>()
        while let page = next {
            try Task.checkCancellation()
            guard pages.insert(page).inserted else { throw Problem(message: "Planning Center repeated a song-library page. Reload the library to try again.") }
            let response = try await api(page, "GET")
            for row in response["data"] as? [[String: Any]] ?? [] {
                guard let id = row["id"] as? String, seen.insert(id).inserted else { continue }
                let attributes = row["attributes"] as? [String: Any] ?? [:]
                if attributes["hidden"] as? Bool == true { continue }
                songs.append(librarySong(id: id, attributes: attributes))
            }
            progress(songs.count)
            next = (response["links"] as? [String: Any])?["next"] as? String
        }
        return songs.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    static func existingLibrarySong(_ song: LibrarySong) -> Presentation? {
        if !song.ccliNumber.isEmpty,
           let existing = Store.shared.presentations.first(where: { $0.ccli.songNumber == song.ccliNumber }) { return existing }
        return Store.shared.presentations.first {
            ChordCharts.loose($0.name) == ChordCharts.loose(song.title)
            && (song.ccliNumber.isEmpty || $0.ccli.songNumber.isEmpty || $0.ccli.songNumber == song.ccliNumber)
        }
    }

    static func importLibrarySongs(ids: [String],
                                   api: (String, String) async throws -> [String: Any] = request,
                                   download: (URL) async throws -> Data = downloadAttachment,
                                   progress: (String) -> Void = { _ in }) async throws -> SongLibraryReport {
        guard !ids.isEmpty else { throw Problem(message: "Choose at least one Planning Center song to import.") }
        var report = SongLibraryReport()
        var seen = Set<String>()
        let ids = ids.filter { seen.insert($0).inserted }
        for (index, id) in ids.enumerated() {
            try Task.checkCancellation()
            var title = id
            do {
                guard !id.isEmpty, id.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-").contains($0) }) else {
                    throw Problem(message: "Invalid Planning Center song ID.")
                }
                let songPath = "/services/v2/songs/" + id
                let response = try await api(songPath, "GET")
                guard let row = response["data"] as? [String: Any], row["id"] as? String == id,
                      let attributes = row["attributes"] as? [String: Any] else {
                    throw Problem(message: "Planning Center returned an unreadable song.")
                }
                let song = librarySong(id: id, attributes: attributes)
                title = song.title
                progress("\(index + 1) of \(ids.count): \(title)")
                // A bulk import never edits an operator's existing song, including its playing key and order.
                if existingLibrarySong(song) != nil { report.skipped.append(title); continue }
                var arrangements: [[String: Any]] = []
                var next: String? = songPath + "/arrangements?include=keys&order=name&per_page=100"
                var pages = Set<String>()
                while let page = next {
                    try Task.checkCancellation()
                    guard pages.insert(page).inserted else { throw Problem(message: "Planning Center repeated an arrangement page.") }
                    let response = try await api(page, "GET")
                    arrangements += (response["data"] as? [[String: Any]] ?? []).filter {
                        let a = $0["attributes"] as? [String: Any] ?? [:]
                        return a["archived_at"] == nil || a["archived_at"] is NSNull
                    }
                    next = (response["links"] as? [String: Any])?["next"] as? String
                }
                var arrangement = arrangements.first {
                    let a = $0["attributes"] as? [String: Any] ?? [:]
                    return LyricParser.parse(a["lyrics"] as? String ?? "").contains { group in
                        group.slides.contains { !$0.plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    }
                }
                var attachment: Presentation?
                if arrangement == nil {
                    // Try arrangement attachments before the song-wide files, retaining the chosen arrangement's order.
                    for candidate in arrangements {
                        guard let arrangementID = candidate["id"] as? String else { continue }
                        let arrangementPath = songPath + "/arrangements/" + arrangementID
                        let relationships = candidate["relationships"] as? [String: Any] ?? [:]
                        let keys = (relationships["keys"] as? [String: Any])?["data"] as? [[String: Any]] ?? []
                        let keyPaths = keys.compactMap { key -> String? in
                            guard let keyID = key["id"] as? String else { return nil }
                            return arrangementPath + "/keys/" + keyID + "/attachments"
                        }
                        let result = await attachedSong(paths: [arrangementPath + "/attachments"] + keyPaths, api: api, download: download)
                        try Task.checkCancellation()
                        report.notes += result.notes.map { title + ": " + $0 }
                        if let presentation = result.presentation { attachment = presentation; arrangement = candidate; break }
                    }
                    if attachment == nil {
                        let result = await attachedSong(paths: [songPath + "/attachments"], api: api, download: download)
                        try Task.checkCancellation()
                        attachment = result.presentation
                        report.notes += result.notes.map { title + ": " + $0 }
                    }
                }
                try Task.checkCancellation()
                // Recheck after network awaits, since another import may have added this song meanwhile.
                var effectiveSong = song
                if effectiveSong.ccliNumber.isEmpty { effectiveSong.ccliNumber = attachment?.ccli.songNumber ?? "" }
                if existingLibrarySong(effectiveSong) != nil { report.skipped.append(title); continue }
                let (presentation, note) = songPresentation(name: title, song: attributes,
                                                          arrangement: arrangement?["attributes"] as? [String: Any] ?? [:],
                                                          attachment: attachment, key: nil, matchExisting: false)
                guard presentation != nil else {
                    report.failed.append(title + ": no usable lyrics or supported SongSelect text attachment. PDF-only songs need a separate file import.")
                    continue
                }
                report.added.append(title)
                report.notes.append(title + ": " + note)
            } catch is CancellationError { throw CancellationError() }
            catch {
                try Task.checkCancellation()
                report.failed.append(title + ": " + error.localizedDescription)
            }
        }
        return report
    }

    private static func librarySong(id: String, attributes: [String: Any]) -> LibrarySong {
        let title = (attributes["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let number = (attributes["ccli_number"] as? NSNumber)?.stringValue ?? attributes["ccli_number"] as? String ?? ""
        return LibrarySong(id: id, title: title.isEmpty ? "Untitled song" : title,
                           author: attributes["author"] as? String ?? "", ccliNumber: number == "0" ? "" : number)
    }
}
