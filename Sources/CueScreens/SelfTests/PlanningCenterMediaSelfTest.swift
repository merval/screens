#if DEBUG
import AppKit
import AVFoundation

@MainActor
enum PlanningCenterMediaSelfTest {
    static func run(_ check: (String, Bool) -> Void) async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("pco-visuals-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8,
                                          samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                          bytesPerRow: 0, bitsPerPixel: 0)!
            for x in 0..<2 { for y in 0..<2 { bitmap.setColor(.blue, atX: x, y: y) } }
            let png = bitmap.representation(using: .png, properties: [:])!
            let video = root.appendingPathComponent("fixture.mov")
            try await makeVideo(video)
            try await PlanningCenter.validateVisualAttachment(video, kind: .video)
            check("pco.visual.realVideo", true)

            var downloads = 0
            var calls: [String] = []
            var revision = "one"
            var selected = "video"
            let imageRow = row("image", "../same.png")
            func api(_ path: String, _ method: String) async throws -> [String: Any] {
                calls.append(method + " " + path)
                if path == "/item/selected_attachment" {
                    return ["data": row(selected, selected == "video" ? "same.mov" : "same.png", ["updated_at": revision])]
                }
                if path == "/item/attachments?per_page=100" {
                    return ["data": [imageRow, row("audio", "track.mp3"), row("pdf", "chart.pdf"),
                                     row("blocked", "blocked.png", ["downloadable": false]),
                                     row("deleted", "deleted.png", ["deleted_at": "now"])], "links": ["next": "/page2"]]
                }
                if path == "/page2" { return ["data": [row("video", "same.mov", ["updated_at": revision]), imageRow]] }
                if path.hasSuffix("/open") {
                    return ["data": ["attributes": ["attachment_url": "https://files.example/" + (path.contains("video") ? "same.mov" : "same.png")]]]
                }
                throw PlanningCenter.Problem(message: "Unexpected request \(path)")
            }
            func download(_ url: URL, _ destination: URL) async throws {
                downloads += 1
                if url.pathExtension == "mov" { try FileManager.default.copyItem(at: video, to: destination) }
                else { try png.write(to: destination) }
            }
            func run(scope: String = "organization-one") async throws -> PlanningCenter.VisualImport {
                try await PlanningCenter.importVisuals(itemPath: "/item", paths: ["/item/attachments"], chooseCue: true,
                                                       directory: root, scope: scope, api: api, download: download)
            }
            let first = try await run()
            check("pco.visual.selectedVideo", first.files.count == 2 && first.cue?.kind == .video && first.cue?.loop == false)
            check("pco.visual.paginationAndDedup", downloads == 2 && calls.contains("GET /page2"))
            check("pco.visual.restrictedAndUnsupported", !calls.contains { $0.contains("/blocked/open") || $0.contains("/deleted/open") || $0.contains("/audio/open") || $0.contains("/pdf/open") })
            check("pco.visual.sanitizedPath", first.files["image"]?.url.lastPathComponent == "same.png" && first.files.values.allSatisfy { $0.path.hasPrefix(root.path + "/Planning Center/") })
            let second = try await run()
            check("pco.visual.reimport", downloads == 2 && first.files == second.files)
            try Data("Not an image".utf8).write(to: first.files["image"]!.url)
            let repaired = try await run()
            check("pco.visual.repairsCorruptCache", downloads == 3 && repaired.files["image"]?.id == first.files["image"]?.id)
            revision = "two"
            let changed = try await run()
            check("pco.visual.revision", downloads == 4 && changed.files["video"]?.path != first.files["video"]?.path
                  && FileManager.default.fileExists(atPath: first.files["video"]!.path))
            let other = try await run(scope: "organization-two")
            check("pco.visual.organizationScope", downloads == 6 && other.files["image"]?.path != first.files["image"]?.path)
            selected = "image"
            let chosenImage = try await run()
            check("pco.visual.selectedImage", chosenImage.cue?.kind == .image && chosenImage.cue?.loop == false)

            let noSelection: (String, String) async throws -> [String: Any] = { path, _ in
                if path.hasSuffix("selected_attachment") { return ["data": NSNull()] }
                if path.contains("?per_page") { return ["data": [row("good", "good.png"), row("broken", "broken.mov")]] }
                return ["data": ["attributes": ["attachment_url": "https://files.example/" + (path.contains("broken") ? "broken.mov" : "good.png")]]]
            }
            let recovered = try await PlanningCenter.importVisuals(itemPath: "/failure", paths: ["/failure/attachments"], chooseCue: true,
                                                                  directory: root, scope: "failure", api: noSelection, download: { _, destination in try png.write(to: destination) })
            check("pco.visual.failureRecovery", recovered.files.count == 1 && recovered.notes.contains { $0.contains("Skipped broken.mov") })
            check("pco.visual.failedAlternativeNotSelected", recovered.cue == nil)

            let unsafe = try await PlanningCenter.importVisuals(itemPath: "/unsafe", paths: ["/unsafe/attachments"], chooseCue: false,
                                                               directory: root, scope: "unsafe", api: { path, _ in
                if path.contains("?per_page") { return ["data": [row("unsafe", "unsafe.png")]] }
                return ["data": ["attributes": ["attachment_url": "http://files.example/unsafe.png"]]]
            }, download: { _, _ in check("pco.visual.unsafeDownloadCalled", false) })
            check("pco.visual.requiresHTTPS", unsafe.files.isEmpty && unsafe.notes.contains { $0.contains("secure download") })

            let oversize = try await PlanningCenter.importVisuals(itemPath: "/large", paths: ["/large/attachments"], chooseCue: false,
                                                                 directory: root, scope: "large", api: { _, method in
                check("pco.visual.oversizeNoOpen", method == "GET")
                return ["data": [row("large", "large.mp4", ["file_size": PlanningCenter.visualAttachmentLimit + 1])]]
            })
            check("pco.visual.oversize", oversize.files.isEmpty && oversize.notes.contains { $0.contains("2 GB") })

            let denied = try await PlanningCenter.importVisuals(itemPath: "/denied", paths: ["/denied/attachments"], chooseCue: true,
                                                               directory: root, scope: "denied", api: { path, _ in
                if path.hasSuffix("selected_attachment") { throw PlanningCenter.Problem(message: "Access denied", statusCode: 403) }
                if path.hasSuffix("/open") { return ["data": ["attributes": ["attachment_url": "https://files.example/same.png"]]] }
                return ["data": [imageRow]]
            }, download: download)
            check("pco.visual.selectionFailure", denied.selectionFailed && denied.files.count == 1 && denied.cue == nil)

            let incomplete = try await PlanningCenter.importVisuals(itemPath: "/incomplete", paths: ["/incomplete/attachments"], chooseCue: true,
                                                                   directory: root, scope: "incomplete", api: { path, _ in
                if path.hasSuffix("selected_attachment") { return ["data": NSNull()] }
                if path == "/unavailable-page" { throw PlanningCenter.Problem(message: "Page unavailable") }
                if path.hasSuffix("/open") { return ["data": ["attributes": ["attachment_url": "https://files.example/same.png"]]] }
                return ["data": [imageRow], "links": ["next": "/unavailable-page"]]
            }, download: download)
            check("pco.visual.incompleteListingNotSelected", incomplete.files.count == 1 && incomplete.listingFailed && incomplete.cue == nil)

            let restrictedSelection = try await PlanningCenter.importVisuals(itemPath: "/restricted", paths: ["/restricted/attachments"], chooseCue: true,
                                                                            directory: root, scope: "restricted", api: { path, _ in
                if path.hasSuffix("selected_attachment") { return ["data": row("selected", "restricted.png", ["downloadable": false])] }
                if path.hasSuffix("/open") { return ["data": ["attributes": ["attachment_url": "https://files.example/same.png"]]] }
                return ["data": [imageRow]]
            }, download: download)
            check("pco.visual.restrictedSelectionNotReplaced", restrictedSelection.files.count == 1 && restrictedSelection.cue == nil)

            let cancelled = Task { @MainActor in
                try await PlanningCenter.importVisuals(itemPath: "/cancel", paths: ["/cancel/attachments"], chooseCue: false,
                                                      directory: root, scope: "cancel", api: noSelection, download: { _, destination in
                    try png.write(to: destination)
                    throw CancellationError()
                })
            }
            do { _ = try await cancelled.value; check("pco.visual.cancellation", false) }
            catch is CancellationError { check("pco.visual.cancellation", true) }
            let leftovers = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
            check("pco.visual.partialCleanup", !leftovers.contains { $0.lastPathComponent.hasPrefix(".download-") })
            try await planImport(png: png, video: video, check)
        } catch {
            check("pco.visual.completed", false)
            print("Planning Center media self-test: \(error.localizedDescription)")
        }
    }

    private static func row(_ id: String, _ name: String, _ extra: [String: Any] = [:]) -> [String: Any] {
        ["type": "Attachment", "id": id, "attributes": ["filename": name, "downloadable": true, "updated_at": "one"].merging(extra) { _, new in new }]
    }

    private static func planImport(png: Data, video: URL, _ check: (String, Bool) -> Void) async throws {
        let store = Store.shared
        let originalShow = store.show
        let originalFocus = UIState.shared.playlistID
        let originalPresentations = Set(store.presentations.map(\.id))
        let organization = "visual-fixture-\(UUID().uuidString)"
        var paths: [String] = []
        var downloads = 0
        let name = "Visual Plan \(UUID().uuidString)"
        var slideFixture = false
        defer {
            let importedPaths = store.show.media.filter { media in !originalShow.media.contains { $0.path == media.path } }.map(\.url)
            for file in importedPaths { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
            for p in store.presentations where !originalPresentations.contains(p.id) { store.delete(p.id) }
            store.editShow { $0 = originalShow }
            UIState.shared.playlistID = originalFocus
        }
        func item(_ id: String, _ sequence: Int, _ kind: String, _ relationships: [String: Any] = [:]) -> [String: Any] {
            ["id": id, "attributes": ["title": id == "announcement" ? "Announcements" : name + " " + id, "sequence": sequence, "item_type": kind], "relationships": relationships]
        }
        func api(_ path: String, _ method: String) async throws -> [String: Any] {
            paths.append(path)
            if path == "/services/v2/service_types?per_page=50" { return ["data": [["id": "test", "attributes": ["name": name]]]] }
            if path.contains("/plans?") { return ["data": [["id": "plan", "attributes": ["title": name]]]] }
            if path == "/services/v2" { return ["data": ["id": organization]] }
            if path.contains("/items?") {
                return ["data": [item("header", 0, "header"), item("clip", 1, "media", ["media": ["data": ["id": "media"]]])], "links": ["next": "/items-page2"]]
            }
            if path == "/items-page2" {
                return ["data": [item("song", 2, "song", ["song": ["data": ["id": "song"]], "arrangement": ["data": ["id": "arr"]]]), item("ambiguous", 3, "item"), item("missing", 4, "media"), item("announcement", 5, "item")],
                        "included": [["type": "Song", "id": "song", "attributes": ["title": name + " song"]], ["type": "Arrangement", "id": "arr", "attributes": ["lyrics": "Verse 1\nSynthetic fixture"]]]]
            }
            if path.hasSuffix("/selected_attachment") {
                if slideFixture && path.contains("/announcement/") { return ["data": row("notice-10", "Notice 10.png")] }
                return ["data": NSNull()]
            }
            if path == "/services/v2/media/media/attachments?per_page=100" { return ["data": [row("clip", "clip.mov")]] }
            if path.contains("/announcement/attachments?") {
                var files = [row("announcement-image", "community-notice.png")]
                if slideFixture {
                    files += [row("notice-10", "Notice 10.png"), row("notice-2", "Notice 2.png"),
                              row("announcement-video", "announcement-video.mov"), row("unavailable", "unavailable.png", ["downloadable": false])]
                }
                return ["data": files]
            }
            if path.contains("/song/attachments?") { return ["data": [row("song-picture", "picture.png")]] }
            if path.contains("/ambiguous/attachments?") { return ["data": [row("one", "one.png"), row("two", "two.png")]] }
            if path.contains("attachments?") { return ["data": []] }
            if path.hasSuffix("/open") {
                return ["data": ["attributes": ["attachment_url": "https://files.example/" + ((path.contains("/clip/") || path.contains("/announcement-video/")) ? "clip.mov" : "picture.png")]]]
            }
            throw PlanningCenter.Problem(message: "Unexpected plan request \(path)")
        }
        func download(_ url: URL, _ destination: URL) async throws {
            downloads += 1
            if url.pathExtension == "mov" { try FileManager.default.copyItem(at: video, to: destination) }
            else { try png.write(to: destination) }
        }
        _ = try await PlanningCenter.importPlan(serviceType: nil, plan: nil, api: api, downloadVisual: download)
        check("pco.visual.defaultOff", downloads == 0 && !paths.contains { $0.contains("attachments") || $0 == "/services/v2" })
        _ = try await PlanningCenter.importPlan(serviceType: nil, plan: nil, importMedia: true, api: api, downloadVisual: download)
        let playlist = store.show.playlists.last!
        check("pco.visual.planOrderAndPagination", playlist.items.count == 6 && playlist.items[1].label == name + " clip")
        if case .media(let media) = playlist.items[1].kind {
            check("pco.visual.mediaRelationship", media.kind == .video && !media.loop && downloads == 5)
        } else { check("pco.visual.mediaRelationship", false) }
        if case .presentation = playlist.items[2].kind { check("pco.visual.songRetained", true) }
        else { check("pco.visual.songRetained", false) }
        check("pco.visual.libraryContainsSongImage", store.show.media.contains { $0.name == "picture.png" })
        if case .placeholder = playlist.items[3].kind { check("pco.visual.ambiguousPlaceholder", true) }
        else { check("pco.visual.ambiguousPlaceholder", false) }
        if case .placeholder = playlist.items[4].kind { check("pco.visual.missingPlaceholder", true) }
        else { check("pco.visual.missingPlaceholder", false) }
        if case .media(let media) = playlist.items[5].kind {
            let announcement = playlist.items[5]
            check("pco.visual.itemTitleDisplayed", announcement.displayTitle(fallback: media.name) == "Announcements"
                  && media.name == "community-notice.png" && announcement.label == "Announcements")
            var unlabeled = PlaylistItem(kind: .media(media))
            check("pco.visual.unlabeledMediaUsesFilename", unlabeled.displayTitle(fallback: media.name) == media.name)
            unlabeled.label = " \n "
            check("pco.visual.blankMediaLabelUsesFilename", unlabeled.displayTitle(fallback: media.name) == media.name)
            let data = try JSONEncoder().encode(announcement)
            let restored = try JSONDecoder().decode(PlaylistItem.self, from: data)
            check("pco.visual.itemTitleSurvivesReload", restored.displayTitle(fallback: media.name) == "Announcements")
        } else { check("pco.visual.itemTitleDisplayed", false) }
        let count = store.show.media.count
        _ = try await PlanningCenter.importPlan(serviceType: nil, plan: nil, importMedia: true, api: api, downloadVisual: download)
        check("pco.visual.planReimport", downloads == 5 && store.show.media.count == count && store.show.playlists.filter { $0.name == playlist.name }.count == 1)

        // Opting in groups every image, regardless of which attachment was selected as a single cue.
        slideFixture = true
        let local = ImageImport.deck("Announcements", [])
        store.update(local)
        let report = try await PlanningCenter.importPlan(serviceType: nil, plan: nil, importMedia: true, imagesAsSlides: true,
                                                        api: api, downloadVisual: download)
        let slidesPlaylist = store.show.playlists.last!
        guard case .presentation(let deckID) = slidesPlaylist.items[5].kind, let deck = store.presentation(deckID) else {
            check("pco.imageSlides.presentationCreated", false)
            return
        }
        let slides = deck.ordered().map(\.slide)
        check("pco.imageSlides.presentationCreated", deck.name == "Announcements" && deck.kind == .other && !deck.loops)
        check("pco.imageSlides.allImagesInNaturalOrder", slides.map { $0.elements.first?.media?.name ?? "" }
              == ["community-notice.png", "Notice 2.png", "Notice 10.png"])
        check("pco.imageSlides.oneImagePerSlide", slides.allSatisfy {
            $0.elements.count == 1 && $0.elements[0].kind == .media && $0.elements[0].media?.kind == .image
                && FileManager.default.fileExists(atPath: $0.elements[0].media!.path)
        })
        check("pco.imageSlides.failuresReported", report.lines.contains { $0.contains("unavailable.png") && $0.contains("Skipped") })
        check("pco.imageSlides.unrelatedLocalDeckPreserved", deckID != local.id && store.presentation(local.id)?.groups == local.groups)
        if case .media(let clip) = slidesPlaylist.items[1].kind {
            check("pco.imageSlides.videoOnlyCueUnchanged", clip.kind == .video && !clip.loop)
        } else { check("pco.imageSlides.videoOnlyCueUnchanged", false) }
        if case .presentation(let songID) = slidesPlaylist.items[2].kind {
            check("pco.imageSlides.songUnchanged", store.presentation(songID)?.kind == .song)
        } else { check("pco.imageSlides.songUnchanged", false) }
        if case .presentation(let id) = slidesPlaylist.items[3].kind {
            check("pco.imageSlides.multipleImagesBecomeDeck", store.presentation(id)?.ordered().count == 2)
        } else { check("pco.imageSlides.multipleImagesBecomeDeck", false) }
        let savedSlides = slides.map(\.id)
        let presentationCount = store.presentations.count
        let downloaded = downloads
        _ = try await PlanningCenter.importPlan(serviceType: nil, plan: nil, importMedia: true, imagesAsSlides: true,
                                               api: api, downloadVisual: download)
        if case .presentation(let nextID) = store.show.playlists.last!.items[5].kind {
            check("pco.imageSlides.reimportUpdatesSameDeck", nextID == deckID && store.presentations.count == presentationCount
                  && store.presentation(nextID)?.ordered().map(\.slide.id) == savedSlides && downloads == downloaded)
        } else { check("pco.imageSlides.reimportUpdatesSameDeck", false) }
        _ = try await PlanningCenter.importPlan(serviceType: nil, plan: nil, importMedia: true, imagesAsSlides: false,
                                               api: api, downloadVisual: download)
        if case .media(let selected) = store.show.playlists.last!.items[5].kind {
            check("pco.imageSlides.toggleOffRestoresMediaCue", selected.name == "Notice 10.png" && downloads == downloaded)
        } else { check("pco.imageSlides.toggleOffRestoresMediaCue", false) }
        _ = try await PlanningCenter.importPlan(serviceType: nil, plan: nil, importMedia: false, imagesAsSlides: true,
                                               api: api, downloadVisual: download)
        check("pco.imageSlides.respectsDownloadOptOut", downloads == downloaded)
    }

    // A few original, silent blue frames exercise the real video decoder without outside media.
    private static func makeVideo(_ url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 32, AVVideoHeightKey: 32])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: 32, kCVPixelBufferHeightKey as String: 32])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? PlanningCenter.Problem(message: "Cannot create fixture video") }
        writer.startSession(atSourceTime: .zero)
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, 32, 32, kCVPixelFormatType_32ARGB, nil, &buffer)
        guard let buffer else { throw PlanningCenter.Problem(message: "Cannot create fixture frame") }
        CVPixelBufferLockBaseAddress(buffer, [])
        if let bytes = CVPixelBufferGetBaseAddress(buffer) { memset(bytes, 255, CVPixelBufferGetDataSize(buffer)) }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        for frame in 0..<3 {
            var attempts = 0
            while !input.isReadyForMoreMediaData && attempts < 100 {
                try await Task.sleep(nanoseconds: 10_000_000)
                attempts += 1
            }
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 3)) else {
                throw writer.error ?? PlanningCenter.Problem(message: "Cannot append fixture frame")
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        if let error = writer.error { throw error }
    }
}
#endif
