#if DEBUG
import Foundation

@MainActor
enum PlanningCenterSongsSelfTest {
    static func run(_ check: (String, Bool) -> Void) async {
        let store = Store.shared
        let originalIDs = Set(store.presentations.map(\.id))
        let originalShow = store.show
        let prefix = "PCO Library Fixture \(UUID().uuidString)"
        defer {
            for p in store.presentations where !originalIDs.contains(p.id) { store.delete(p.id) }
            store.editShow { $0 = originalShow }
        }
        func row(_ id: String, _ a: [String: Any]) -> [String: Any] { ["id": id, "attributes": a] }
        var listed: [String] = []
        do {
            let songs = try await PlanningCenter.librarySongs(api: { path, method in
                listed.append(path)
                check("pco.songs.readOnlyListing", method == "GET")
                if path == "/songs-page2" {
                    return ["data": [row("two", ["title": "Alpha", "author": "Fixture Author", "ccli_number": 87654]),
                                     row("one", ["title": "Repeated"]), row("hidden", ["title": "Hidden", "hidden": true])]]
                }
                return ["data": [row("one", ["title": "Beta", "ccli_number": 0])], "links": ["next": "/songs-page2"]]
            })
            check("pco.songs.paginationAndDedup", listed.count == 2 && songs.map(\.title) == ["Alpha", "Beta"])
            check("pco.songs.query", songs[0].matches("fixture author") && songs[0].matches("876") && songs[0].matches(" ALPHA ") && !songs[1].matches("unmatched"))
            check("pco.songs.zeroCCLI", songs[1].ccliNumber.isEmpty)
            do {
                _ = try await PlanningCenter.librarySongs(api: { _, _ in ["data": [], "links": ["next": "/loop"]] })
                check("pco.songs.paginationLoop", false)
            } catch { check("pco.songs.paginationLoop", true) }

            var existing = Presentation(name: prefix + " renamed", groups: [SlideGroup(name: "Verse 1", color: .white, slides: [.text("Local fixture")])])
            existing.ccli.songNumber = "12345001"
            existing.playKey = "E"
            store.update(existing)
            existing = store.presentation(existing.id)!
            var calls: [String] = []
            var downloads = 0
            let songAttributes: [String: [String: Any]] = [
                "lyrics": ["title": prefix + " Lyrics", "author": "Fixture Writer", "copyright": "Synthetic Publisher", "ccli_number": 12345002],
                "attachment": ["title": prefix + " Attachment", "ccli_number": 12345003],
                "existing": ["title": prefix + " remote title", "ccli_number": 12345001],
                "pdf": ["title": prefix + " PDF"],
                "denied": ["title": prefix + " Denied"],
                "songfile": ["title": prefix + " Song file"],
                "keyfile": ["title": prefix + " Key file"],
                "conflict": ["title": existing.name, "ccli_number": 12345004]
            ]
            let text = "Attachment Fixture\n\nVerse 1\nSynthetic attachment line\n\nCCLI Song # 12345003\nFixture Attachment Writer"
            func api(_ path: String, _ method: String) async throws -> [String: Any] {
                calls.append(method + " " + path)
                if path == "/services/v2/songs/denied" { throw PlanningCenter.Problem(message: "Access denied", statusCode: 403) }
                if let attributes = songAttributes[String(path.split(separator: "/").last ?? "")], !path.contains("?") {
                    return ["data": row(String(path.split(separator: "/").last!), attributes)]
                }
                if path == "/arrangements-page2" {
                    return ["data": [row("usable", ["name": "Sunday", "lyrics": "Verse 1\nSynthetic lyric line\n\nChorus\nAnother fixture line", "chord_chart": "Verse 1\n[C]Synthetic lyric line\nChorus\n[G]Another fixture line", "sequence": ["Chorus", "Verse 1", "Chorus"]])]]
                }
                if path.contains("/lyrics/arrangements?") {
                    return ["data": [row("archived", ["archived_at": "now", "lyrics": "Old fixture"]), row("empty", ["name": "Empty", "lyrics": " "])], "links": ["next": "/arrangements-page2"]]
                }
                if path.contains("/conflict/arrangements?") { return ["data": [row("conflict-arr", ["name": "Default", "lyrics": "Verse 1\nDifferent fixture song"])]] }
                if path.contains("/keyfile/arrangements?") {
                    var arrangement = row("key-arr", ["name": "Key attachment", "sequence": ["Verse 1", "Verse 1"]])
                    arrangement["relationships"] = ["keys": ["data": [["id": "D"]]]]
                    return ["data": [arrangement]]
                }
                if path.contains("/arrangements?") { return ["data": [row("default", ["name": "Default"])]] }
                if path.hasSuffix("/open") {
                    let name = path.contains("/songfile/") ? "songwide.txt" : (path.contains("/keyfile/") ? "keyfile.txt" : "fixture.txt")
                    return ["data": ["attributes": ["attachment_url": "https://files.example/" + name]]]
                }
                if path.contains("/attachment/arrangements/default/attachments?") || path.contains("/songfile/attachments?") || path.contains("/keys/D/attachments?") {
                    return ["data": [row("text", ["filename": "fixture.txt", "downloadable": true])]]
                }
                if path.contains("/pdf/") && path.contains("attachments?") {
                    return ["data": [row("chart", ["filename": "chart.pdf", "downloadable": true])]]
                }
                if path.contains("attachments?") { return ["data": []] }
                throw PlanningCenter.Problem(message: "Unexpected request \(path)")
            }
            func download(_ url: URL) async throws -> Data {
                downloads += 1
                let number = url.lastPathComponent == "songwide.txt" ? "12345005" : (url.lastPathComponent == "keyfile.txt" ? "12345006" : "12345003")
                return Data(text.replacingOccurrences(of: "12345003", with: number).utf8)
            }
            let report = try await PlanningCenter.importLibrarySongs(ids: ["existing", "lyrics", "attachment", "pdf", "denied", "songfile", "conflict", "lyrics", "keyfile"], api: api, download: download)
            check("pco.songs.bulkReport", report.added.count == 5 && report.skipped.count == 1 && report.failed.count == 2)
            check("pco.songs.existingUntouched", store.presentation(existing.id) == existing && !calls.contains { $0.contains("/existing/arrangements") })
            check("pco.songs.pdfAndErrorRecovery", report.failed.contains { $0.contains("PDF-only") } && report.failed.contains { $0.contains("Access denied") } && downloads == 3)
            check("pco.songs.keyAttachment", store.presentations.first { $0.name == prefix + " Key file" }?.arrangements.last?.groupIDs.count == 2)
            if let lyrics = store.presentations.first(where: { $0.name == prefix + " Lyrics" }) {
                check("pco.songs.credits", lyrics.ccli.author == "Fixture Writer" && lyrics.ccli.songNumber == "12345002" && lyrics.ccli.publisher == "Synthetic Publisher")
                check("pco.songs.arrangementAndChords", lyrics.arrangements.last?.groupIDs.count == 3 && lyrics.groups.first?.slides.first?.chords != nil)
            } else { check("pco.songs.credits", false) }
            check("pco.songs.titleCollisionDoesNotOverwrite", store.presentations.filter { $0.name == existing.name }.count == 2 && store.presentation(existing.id) == existing)
            check("pco.songs.noPlaylistChanges", store.show.playlists == originalShow.playlists)
            let before = calls.count
            let repeated = try await PlanningCenter.importLibrarySongs(ids: ["lyrics", "attachment", "conflict"], api: api, download: download)
            check("pco.songs.reimportSkips", repeated.added.isEmpty && repeated.skipped.count == 3 && calls.count - before == 3 && downloads == 3)
            do {
                _ = try await PlanningCenter.importLibrarySongs(ids: [], api: api, download: download)
                check("pco.songs.emptySelection", false)
            } catch { check("pco.songs.emptySelection", true) }
            let invalid = try await PlanningCenter.importLibrarySongs(ids: ["../other"], api: { _, _ in
                check("pco.songs.invalidIDRequested", false); return [:]
            })
            check("pco.songs.invalidID", invalid.failed.count == 1)
            let cancelled = Task { @MainActor in
                try await PlanningCenter.importLibrarySongs(ids: ["cancel"], api: { _, _ in throw CancellationError() })
            }
            do { _ = try await cancelled.value; check("pco.songs.cancellation", false) }
            catch is CancellationError { check("pco.songs.cancellation", true) }

            let url = URL(string: "https://api.planningcenteronline.com/services/v2/songs")!
            let limited = HTTPURLResponse(url: url, statusCode: 429, httpVersion: nil, headerFields: ["Retry-After": "31"])!
            check("pco.songs.retryAfter", PlanningCenter.apiCooldown(limited) == 31)
            let exhausted = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
                                            headerFields: ["X-PCO-API-Request-Rate-Limit": "25", "X-PCO-API-Request-Rate-Count": "25", "X-PCO-API-Request-Rate-Period": "40"])!
            check("pco.songs.serverQuota", PlanningCenter.apiCooldown(exhausted) == 40)
        } catch {
            check("pco.songs.completed", false)
            print("Planning Center song library self-test: \(error.localizedDescription)")
        }
    }
}
#endif
