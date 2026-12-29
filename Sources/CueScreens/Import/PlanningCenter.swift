import Foundation

/// Planning Center Services: the church's plan becomes the
/// playlist. Headers stay headers, songs match the library (or are built from
/// Planning Center's lyrics, attached SongSelect exports, and chord chart when the library lacks them), the
/// plan's key becomes the song's playing key, and the arrangement's sequence
/// becomes its arrangement.
///
/// Signs in with a Personal Access Token (an application ID and secret the
/// church makes at api.planningcenteronline.com), kept in the keychain.
@MainActor
enum PlanningCenter {
    static let appIDKey = "planningcenter.appid"
    static let secretKey = "planningcenter.secret"

    struct Problem: LocalizedError {
        var message: String
        var statusCode: Int? = nil
        var credentialAccessRequired = false
        var requiresCredentialAccess: Bool { credentialAccessRequired || statusCode == 401 || statusCode == 403 }
        var errorDescription: String? { message }
    }

    static let liveBase = "https://api.planningcenteronline.com"

    /// Debug builds can point at the stand-in server (Tools/dev/pco_mock.py). A release build always talks to
    /// Planning Center itself, so nothing in the environment can send a church's credentials somewhere else.
    static var base: String {
        #if DEBUG
        return ProcessInfo.processInfo.environment["CUESCREENS_PCO_BASE"] ?? liveBase
        #else
        return liveBase
        #endif
    }

    /// The stand-in server's "id:secret", debug builds only. A release build reads only the keychain.
    static var testToken: [String]? {
        #if DEBUG
        return ProcessInfo.processInfo.environment["CUESCREENS_PCO_TOKEN"]?.split(separator: ":", maxSplits: 1).map(String.init)
        #else
        return nil
        #endif
    }
    static var signedIn: Bool {
        guard !PreviewRuntime.isActive else { return false }
        return credentialSession.isSaved(contains: Keychain.contains)
    }

    static let credentialsUnavailableMessage = "Planning Center credentials are unavailable. In Settings, General, Planning Center, choose Test to retry access or save your Personal Access Token."

    static func save(appID: String, secret: String) {
        Keychain.set(appIDKey, appID.trimmingCharacters(in: .whitespacesAndNewlines))
        Keychain.set(secretKey, secret.trimmingCharacters(in: .whitespacesAndNewlines))
        credentialSession.replace(appID: appID, secret: secret)
    }

    // MARK: HTTP

    static func get(_ path: String) async throws -> [String: Any] {
        try await request(path, method: "GET")
    }

    static func request(_ path: String, method: String) async throws -> [String: Any] {
        // Debug tests pass a token for the stand-in server instead of touching the keychain.
        guard let url = URL(string: path.hasPrefix("http") ? path : base + path) else { throw Problem(message: "Bad address \(path).") }
        guard let origin = URL(string: base), url.scheme == origin.scheme, url.host == origin.host, url.port == origin.port,
              url.user == nil, url.password == nil else { throw Problem(message: "Unrecognized Planning Center API address.") }
        let credentials: Credentials?
        if let token = testToken, token.count == 2 {
            credentials = Credentials(appID: token[0], secret: token[1])
        } else {
            credentials = credentialSession.load(read: Keychain.getSilently)
        }
        guard let credentials, !credentials.appID.isEmpty, !credentials.secret.isEmpty else {
            throw Problem(message: credentialsUnavailableMessage, credentialAccessRequired: true)
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 15
        req.setValue("Basic " + Data("\(credentials.appID):\(credentials.secret)".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        req.setValue(AppIdentity.name, forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral, delegate: PlanningCenterRedirects(origin: url), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        // Bulk song imports share the server's cooldown instead of assuming a fixed request quota.
        // https://api.planningcenteronline.com/docs/overview/rate-limiting
        for attempt in 0..<3 {
            let delay = apiResumeAfter.timeIntervalSinceNow
            if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
            try Task.checkCancellation()
            let (data, resp) = try await session.data(for: req)
            let http = resp as? HTTPURLResponse
            let code = http?.statusCode ?? 0
            if let http {
                apiResumeAfter = max(apiResumeAfter, Date().addingTimeInterval(apiCooldown(http)))
            }
            if code == 429 && attempt < 2 { continue }
            if code == 401 { throw Problem(message: "Planning Center didn't accept the token. Check the application ID and secret.", statusCode: code) }
            if code == 403 { throw Problem(message: "This Planning Center token can't see Services. Give it access to Services.", statusCode: code) }
            guard (200..<300).contains(code), let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw Problem(message: "Planning Center answered \(code).", statusCode: code)
            }
            return obj
        }
        throw Problem(message: "Planning Center is busy. Try again shortly.", statusCode: 429)
    }

    private static var apiResumeAfter = Date.distantPast

    static func apiCooldown(_ response: HTTPURLResponse, now: Date = Date()) -> TimeInterval {
        if response.statusCode == 429 {
            if let retry = response.value(forHTTPHeaderField: "Retry-After") {
                if let seconds = Double(retry), seconds.isFinite { return max(1, seconds) }
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.timeZone = TimeZone(secondsFromGMT: 0)
                formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
                if let date = formatter.date(from: retry) { return max(1, date.timeIntervalSince(now)) }
            }
            if let period = Double(response.value(forHTTPHeaderField: "X-PCO-API-Request-Rate-Period") ?? ""), period.isFinite {
                return max(1, period)
            }
            return 20
        }
        if let limit = Int(response.value(forHTTPHeaderField: "X-PCO-API-Request-Rate-Limit") ?? ""),
           let count = Int(response.value(forHTTPHeaderField: "X-PCO-API-Request-Rate-Count") ?? ""), count >= limit,
           let period = Double(response.value(forHTTPHeaderField: "X-PCO-API-Request-Rate-Period") ?? ""), period.isFinite {
            return max(0, period)
        }
        return 0
    }

    private static func rows(_ obj: [String: Any]) -> [[String: Any]] { obj["data"] as? [[String: Any]] ?? [] }
    private static func attrs(_ r: [String: Any]) -> [String: Any] { r["attributes"] as? [String: Any] ?? [:] }
    private static func relID(_ r: [String: Any], _ name: String) -> String? {
        ((r["relationships"] as? [String: Any])?[name] as? [String: Any]).flatMap { ($0["data"] as? [String: Any])?["id"] as? String }
    }

    // MARK: Reading

    struct ServiceType { var id: String; var name: String }
    struct Plan { var id: String; var title: String; var dates: String; var date: Date? }

    static func serviceTypes(api: (String, String) async throws -> [String: Any] = request) async throws -> [ServiceType] {
        rows(try await api("/services/v2/service_types?per_page=50", "GET")).map {
            ServiceType(id: $0["id"] as? String ?? "", name: attrs($0)["name"] as? String ?? "Service")
        }
    }

    static func plans(_ serviceType: String, api: (String, String) async throws -> [String: Any] = request) async throws -> [Plan] {
        let iso = ISO8601DateFormatter()
        return rows(try await api("/services/v2/service_types/\(serviceType)/plans?filter=future&order=sort_date&per_page=10", "GET")).map {
            let a = attrs($0)
            return Plan(id: $0["id"] as? String ?? "", title: a["title"] as? String ?? "",
                        dates: a["dates"] as? String ?? "", date: (a["sort_date"] as? String).flatMap { iso.date(from: $0) })
        }
    }

    /// A service type by id or name, the first when none is given.
    static func serviceType(_ v: String?, api: (String, String) async throws -> [String: Any] = request) async throws -> ServiceType {
        let all = try await serviceTypes(api: api)
        guard !all.isEmpty else { throw Problem(message: "This Planning Center account has no service types.") }
        guard let v, !v.isEmpty else { return all[0] }
        if let t = all.first(where: { $0.id == v || $0.name.caseInsensitiveCompare(v) == .orderedSame }) { return t }
        if let t = all.first(where: { $0.name.lowercased().contains(v.lowercased()) }) { return t }
        throw Problem(message: "No service type called \(v). There are: \(all.map(\.name).joined(separator: ", ")).")
    }

    // MARK: Importing

    struct Result { var playlist: String; var lines: [String] }

    /// The plan (by id, or the next one) as a playlist. A playlist already
    /// made from this plan is replaced, so pulling again after the worship
    /// leader edits the plan keeps one copy.
    static func importPlan(serviceType: String?, plan planID: String?, attachPads: Bool = false,
                           importMedia: Bool = false, imagesAsSlides: Bool = false,
                           api: (String, String) async throws -> [String: Any] = request,
                           downloadVisual: (URL, URL) async throws -> Void = downloadVisualAttachment,
                           validateVisual: (URL, MediaKind) async throws -> Void = validateVisualAttachment,
                           progress: (String) -> Void = { _ in }) async throws -> Result {
        let type = try await PlanningCenter.serviceType(serviceType, api: api)
        let plans = try await PlanningCenter.plans(type.id, api: api)
        guard let plan = planID.flatMap({ p in plans.first { $0.id == p } }) ?? plans.first else {
            throw Problem(message: "\(type.name) has no upcoming plans.")
        }
        let planPath = "/services/v2/service_types/\(type.id)/plans/\(plan.id)"
        var included: [String: [String: Any]] = [:]
        var items: [[String: Any]] = []
        var next: String? = planPath + "/items?include=song,arrangement,key" + (importMedia ? ",media" : "") + "&per_page=100"
        var pages = Set<String>()
        while let page = next, pages.insert(page).inserted {
            try Task.checkCancellation()
            let obj = try await api(page, "GET")
            for inc in obj["included"] as? [[String: Any]] ?? [] {
                if let t = inc["type"] as? String, let id = inc["id"] as? String { included["\(t)/\(id)"] = attrs(inc) }
            }
            items += rows(obj)
            next = (obj["links"] as? [String: Any])?["next"] as? String
        }
        items.sort { (attrs($0)["sequence"] as? Int ?? 0) < (attrs($1)["sequence"] as? Int ?? 0) }
        var scope = ""
        if importMedia {
            // Organization is the documented root resource, not a value inferred from the token.
            // https://api.planningcenteronline.com/docs/apps/services/versions/2018-11-01/vertices/organization
            let organization = try await api("/services/v2", "GET")
            guard let id = (organization["data"] as? [String: Any])?["id"] as? String, !id.isEmpty else {
                throw Problem(message: "Could not identify the Planning Center organization for media storage.")
            }
            scope = base + "/" + id
        }

        let store = Store.shared
        var pl = Playlist(name: type.name + " · " + (plan.dates.isEmpty ? plan.title : plan.dates), date: plan.date)
        var lines: [String] = []
        for item in items {
            try Task.checkCancellation()
            let a = attrs(item)
            let itemPath = planPath + "/items/" + (item["id"] as? String ?? "")
            let itemType = a["item_type"] as? String ?? "item"
            let paths = attachmentPaths(item: item, itemPath: itemPath)
            var visuals = VisualImport()
            if importMedia && itemType != "header" {
                progress("Reading image/video attachments…")
                visuals = try await importVisuals(itemPath: itemPath, paths: paths, chooseCue: itemType != "song",
                                                 directory: store.mediaDir, scope: scope, api: api,
                                                 download: downloadVisual, validate: validateVisual, progress: progress)
                store.editShow { show in
                    for media in visuals.files.values.sorted(by: { $0.path < $1.path }) where !show.media.contains(where: { $0.path == media.path }) {
                        show.media.append(media)
                    }
                }
            }
            let title = (a["title"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            switch itemType {
            case "header":
                pl.items.append(PlaylistItem(kind: .header(title)))
            case "song":
                let song = relID(item, "song").flatMap { included["Song/\($0)"] } ?? [:]
                let arr = relID(item, "arrangement").flatMap { included["Arrangement/\($0)"] } ?? [:]
                let key = relID(item, "key").flatMap { included["Key/\($0)"] } ?? [:]
                let name = (song["title"] as? String) ?? title
                var attachment: Presentation?
                var attachmentNotes: [String] = []
                let hasLocal = store.presentations.contains { ChordCharts.loose($0.name) == ChordCharts.loose(name) }
                if !hasLocal && (arr["lyrics"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let result = await attachedSong(paths: paths, api: api, download: downloadAttachment)
                    attachment = result.presentation
                    attachmentNotes = result.notes
                }
                let importedKey = (key["name"] as? String) ?? (key["starting_key"] as? String) ?? (a["key_name"] as? String)
                let (p, how) = songPresentation(name: name, song: song, arrangement: arr, attachment: attachment, key: importedKey)
                if var p {
                    if attachPads {
                        attachmentNotes.append(attachPad(to: &p, key: importedKey, media: store.show.media))
                        store.update(p)
                    }
                    var it = PlaylistItem(kind: .presentation(p.id))
                    it.arrangementID = p.arrangementID
                    pl.items.append(it)
                }
                lines.append("\(name): " + ([how] + attachmentNotes + visuals.notes).joined(separator: "; "))
            default:
                // Announcements, the message, the offering: the library's copy when there is one.
                let want = ChordCharts.loose(title)
                if importMedia && imagesAsSlides,
                   let presentation = imageSlidePresentation(title: title, visuals: visuals, scope: scope, itemPath: itemPath) {
                    store.update(presentation)
                    pl.items.append(PlaylistItem(kind: .presentation(presentation.id)))
                    visuals.notes.append("Created \(presentation.ordered().count) image slides")
                } else if let media = visuals.cue {
                    var cue = PlaylistItem(kind: .media(media))
                    cue.label = title.isEmpty ? nil : title
                    pl.items.append(cue)
                    visuals.notes.append("Added image/video cue")
                } else if importMedia && (itemType == "media" || visuals.selectedID != nil || !visuals.candidateIDs.isEmpty || visuals.selectionFailed || visuals.listingFailed) {
                    pl.items.append(PlaylistItem(kind: .placeholder(title.isEmpty ? "Media" : title)))
                    visuals.notes.append("Choose an image/video for this entry in Screens")
                } else if let p = store.presentations.first(where: { ChordCharts.loose($0.name) == want }) {
                    pl.items.append(PlaylistItem(kind: .presentation(p.id)))
                } else if !title.isEmpty {
                    pl.items.append(PlaylistItem(kind: .header(title)))
                }
                if !visuals.notes.isEmpty { lines.append(title + ": " + visuals.notes.joined(separator: "; ")) }
            }
        }
        try Task.checkCancellation()
        store.editShow { s in
            s.playlists.removeAll { $0.name == pl.name }
            s.playlists.append(pl)
        }
        UIState.shared.playlistID = pl.id
        return Result(playlist: pl.name, lines: lines)
    }

    private static func attachmentPaths(item: [String: Any], itemPath: String) -> [String] {
        var paths = [itemPath + "/attachments"]
        if let mediaID = relID(item, "media") { paths.append("/services/v2/media/\(mediaID)/attachments") }
        if let songID = relID(item, "song") {
            let songPath = "/services/v2/songs/\(songID)"
            if let arrangementID = relID(item, "arrangement") {
                let arrangementPath = songPath + "/arrangements/\(arrangementID)"
                if let keyID = relID(item, "key") { paths.append(arrangementPath + "/keys/\(keyID)/attachments") }
                paths.append(arrangementPath + "/attachments")
            }
            paths.append(songPath + "/attachments")
        }
        return paths
    }

    /// The library's copy of a song, or one built from Planning Center's
    /// lyrics. Either way the plan's key and the arrangement's order apply.
    static func songPresentation(name: String, song: [String: Any], arrangement: [String: Any], attachment: Presentation? = nil, key: String?, matchExisting: Bool = true) -> (Presentation?, String) {
        let store = Store.shared
        let want = ChordCharts.loose(name)
        var notes: [String] = []
        var p: Presentation
        if matchExisting, let found = store.presentations.first(where: { ChordCharts.loose($0.name) == want }) {
            p = found
            notes.append("in the library")
        } else if let lyrics = arrangement["lyrics"] as? String, !lyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            p = Presentation(name: name, kind: .song)
            p.groups = LyricParser.parse(lyrics)
            p.themeID = nil   // follows its type's theme
            if let author = song["author"] as? String { p.ccli.author = author }
            if let n = song["ccli_number"] { p.ccli.songNumber = "\(n)" }
            notes.append("built from Planning Center's lyrics")
        } else if let attachment {
            p = attachment
            p.name = name
            if p.ccli.author.isEmpty { p.ccli.author = song["author"] as? String ?? "" }
            if p.ccli.songNumber.isEmpty, let number = song["ccli_number"] { p.ccli.songNumber = "\(number)" }
            notes.append("built from attached SongSelect file")
        } else {
            return (nil, "not in the library, and Planning Center has no usable lyrics or SongSelect attachment for it")
        }
        if p.ccli.publisher.isEmpty { p.ccli.publisher = song["copyright"] as? String ?? "" }
        // Chords: Planning Center's chart, when the song has none yet.
        if !p.groups.contains(where: { $0.slides.contains { $0.chords != nil } }),
           let chart = arrangement["chord_chart"] as? String, chart.contains("[") {
            var c = ChordChart.parse(chart)
            if c.key == nil { c.key = arrangement["chord_chart_key"] as? String }
            let r = ChordChart.attach(c, to: p)
            if r.matched > 0 { p = r.presentation; notes.append("chords on \(r.matched) of \(r.total) lines") }
        }
        if let k = key?.trimmingCharacters(in: .whitespaces), !k.isEmpty, Transpose.pitch(k.replacingOccurrences(of: "m", with: "")) != nil {
            p.playKey = k
            notes.append("plays in \(k)")
        }
        // The arrangement's sequence: ["Verse 1", "Chorus", "Verse 2", "Chorus"].
        if let seq = arrangement["sequence"] as? [String], !seq.isEmpty {
            let ids = seq.compactMap { s in
                p.groups.first { $0.name.caseInsensitiveCompare(s) == .orderedSame }?.id
                    ?? p.groups.first { ChordCharts.loose($0.name) == ChordCharts.loose(s) }?.id
            }
            if ids.count >= max(1, seq.count / 2) {
                let arrName = (arrangement["name"] as? String) ?? "Planning Center"
                p.arrangements.removeAll { $0.name == arrName }
                let a = Arrangement(name: arrName, groupIDs: ids)
                p.arrangements.append(a)
                p.arrangementID = a.id
                notes.append("arrangement \(arrName)")
            }
        }
        store.update(p)
        return (p, notes.joined(separator: ", "))
    }
}

/// Planning Center for the assistant.
@MainActor
enum PlanningCenterTools {
    typealias Outcome = AssistantTools.Outcome

    nonisolated(unsafe) static let definitions: [[String: Any]] = [[
        "name": "planning_center", "eager_input_streaming": true,
        "description": """
            Planning Center Services. status says whether it's connected; service_types lists them; plans lists a \
            service type's upcoming plans; import makes the plan (the next one unless plan is given) into a playlist: \
            headers, songs matched to the library or built from Planning Center's lyrics, attached SongSelect text exports, and chord charts, each song's \
            key and arrangement. songs browses the connected church's stored song library, filtered by query; import_songs imports selected song_ids without a plan, skipping existing songs. It does not search or import from SongSelect itself. import_media downloads attached images/videos into the library and uses a selected or sole file as a non-song playlist cue. Videos play once. With import_media enabled, images_as_slides groups each non-song item's images into a presentation, one slide per image in filename order. Reimporting updates these presentations. Importing the same plan again replaces its playlist.
            """,
        "input_schema": ["type": "object", "properties": [
            "action": ["type": "string", "enum": ["status", "service_types", "plans", "import", "songs", "import_songs"]],
            "query": ["type": "string", "description": "Filter the connected Planning Center song library by title, author, or CCLI number"],
            "song_ids": ["type": "array", "items": ["type": "string"], "description": "Song IDs from songs to import into the library without a plan; existing songs are skipped"],
            "service_type": ["type": "string", "description": "Name or id; the first one if omitted"],
            "plan": ["type": "string", "description": "Plan id from plans; the next plan if omitted"],
            "import_media": ["type": "boolean", "description": "Download attached images and videos for offline use, and add selected or sole attachments as non-song playlist cues; default false"],
            "images_as_slides": ["type": "boolean", "description": "With import_media enabled, make one presentation per non-song item with one slide per attached image; default false"],
            "attach_pads": ["type": "boolean", "description": "Attach a matching pad audio file from the media library by the plan's song key; default false"],
        ], "required": ["action"]],
    ]]

    static func run(_ input: [String: Any]) async throws -> Outcome {
        switch input["action"] as? String ?? "status" {
        case "songs":
            let songs = try await PlanningCenter.librarySongs().filter { $0.matches(input["query"] as? String ?? "") }
            let text = songs.prefix(100).map { "\($0.title) · \($0.author) · CCLI \($0.ccliNumber) (id \($0.id))" }.joined(separator: "\n")
            return Outcome(text: text.isEmpty ? "No matching songs in the Planning Center library." : text + (songs.count > 100 ? "\nShowing 100 of \(songs.count). Narrow query to find more songs." : ""))
        case "import_songs":
            let report = try await PlanningCenter.importLibrarySongs(ids: input["song_ids"] as? [String] ?? [])
            return Outcome(text: ([report.summary] + report.failed + report.notes).joined(separator: "\n"), summary: report.summary)
        case "service_types":
            let t = try await PlanningCenter.serviceTypes()
            return Outcome(text: t.map { "\($0.name) (id \($0.id))" }.joined(separator: "\n"))
        case "plans":
            let type = try await PlanningCenter.serviceType(input["service_type"] as? String)
            let plans = try await PlanningCenter.plans(type.id)
            return Outcome(text: "\(type.name):\n" + plans.map { "\($0.dates) \($0.title.isEmpty ? "" : "· \($0.title) ")(id \($0.id))" }.joined(separator: "\n"))
        case "import":
            let r = try await PlanningCenter.importPlan(serviceType: input["service_type"] as? String, plan: input["plan"] as? String, attachPads: input["attach_pads"] as? Bool ?? false, importMedia: input["import_media"] as? Bool ?? false, imagesAsSlides: input["images_as_slides"] as? Bool ?? false)
            return Outcome(text: "Made the playlist \(r.playlist).\n" + r.lines.joined(separator: "\n"), summary: "Planning Center: \(r.playlist)")
        default:
            return Outcome(text: PlanningCenter.signedIn ? "Planning Center is connected." : "Planning Center isn't connected. The church adds a Personal Access Token in Settings, General, Planning Center.")
        }
    }
}
