#if DEBUG
import Foundation
import SwiftUI

@MainActor
enum PlanningCenterSelfTest {
    private static func headerBars(_ check: (String, Bool) -> Void) {
        // Sample the far side of the actual row: a colored dot beside the label must fail this check.
        for (name, color) in [("default", Optional<RGBA>.none), ("custom", RGBA(hex: "#245580"))] {
            let renderer = ImageRenderer(content: HeaderBand(name: .constant("Service section"), color: color)
                .frame(width: 320).background(Signal.surface).preferredColorScheme(.dark))
            renderer.scale = 1
            guard let image = renderer.cgImage else { check("playlist.headerBar." + name, false); continue }
            let bitmap = NSBitmapImageRep(cgImage: image)
            let pixel = bitmap.colorAt(x: 300, y: image.height / 2)?.usingColorSpace(.sRGB)
            // Compare through the same renderer so platform color conversion is identical.
            let reference = ImageRenderer(content: (color ?? HeaderColors.fallback).color.opacity(0.12)
                .frame(width: 320, height: 24).background(Signal.surface).preferredColorScheme(.dark))
            reference.scale = 1
            let expected = reference.cgImage.flatMap { NSBitmapImageRep(cgImage: $0).colorAt(x: 300, y: 12)?.usingColorSpace(.sRGB) }
            check("playlist.headerBar." + name, image.width == 320 && (24...28).contains(image.height) && pixel != nil && expected != nil
                  && abs(pixel!.redComponent - expected!.redComponent) < 0.01
                  && abs(pixel!.greenComponent - expected!.greenComponent) < 0.01
                  && abs(pixel!.blueComponent - expected!.blueComponent) < 0.01)
        }
    }

    static func run(_ check: (String, Bool) -> Void) async {
        headerBars(check)
        PlanningCenterCredentialsSelfTest.run(check)
        pads(check)
        await PlanningCenterMediaSelfTest.run(check)
        await PlanningCenterSongsSelfTest.run(check)
        // Synthetic text and metadata, not a real song or SongSelect download.
        let text = "Attachment Fixture\n\nVerse 1\nFixture line one\n\nChorus\nFixture line two\n\nCCLI Song # 1234567\nTest Author\n© 2026 Test Publisher\nCCLI License # 7654321"
        let data = Data(text.utf8)
        func row(_ id: String, _ name: String, _ extra: [String: Any] = [:]) -> [String: Any] {
            ["id": id, "attributes": ["filename": name, "downloadable": true].merging(extra) { _, new in new }]
        }
        let parsed = try? PlanningCenter.parseSongSelectAttachment(data, filename: "fixture.txt")
        check("pco.attachmentCredits", parsed?.name == "Attachment Fixture" && parsed?.ccli.songNumber == "1234567"
              && parsed?.ccli.author == "Test Author" && parsed?.ccli.publisher == "Test Publisher" && parsed?.ccli.copyrightYear == "2026")
        check("pco.attachmentSections", parsed?.groups.map(\.name) == ["Verse 1", "Chorus"])
        let utf16 = text.data(using: .utf16)!
        check("pco.attachmentUTF16", (try? PlanningCenter.parseSongSelectAttachment(utf16, filename: "fixture.txt"))?.ccli.songNumber == "1234567")
        let chordpro = "{title: Chord Fixture}\n{ccli: 1234567}\n{comment: Verse 1}\n[C]Fixture line"
        check("pco.attachmentChordPro", (try? PlanningCenter.parseSongSelectAttachment(Data(chordpro.utf8), filename: "fixture.cho"))?.groups.first?.slides.first?.chords != nil)
        check("pco.rejectHTML", (try? PlanningCenter.parseSongSelectAttachment(Data("<html>CCLI Song # 123</html>".utf8), filename: "bad.txt")) == nil)
        check("pco.rejectUnmarkedText", (try? PlanningCenter.parseSongSelectAttachment(Data("Just a note".utf8), filename: "note.txt")) == nil)
        check("pco.rejectOversize", (try? PlanningCenter.parseSongSelectAttachment(Data(repeating: 65, count: PlanningCenter.attachmentLimit + 1), filename: "big.txt")) == nil)

        var calls: [String] = []
        var downloads = 0
        let result = await PlanningCenter.attachedSong(paths: ["/item/attachments", "/arrangement/attachments"], api: { path, method in
            calls.append(method + " " + path)
            switch path {
            case "/item/attachments?per_page=100":
                return ["data": [row("pdf", "chart.pdf"), row("blocked", "blocked.txt", ["downloadable": false])], "links": ["next": "/page2"]]
            case "/page2":
                return ["data": [row("broken", "broken.txt", ["content": "not a song"])]]
            case "/arrangement/attachments?per_page=100":
                return ["data": [row("good", "fixture.txt")]]
            case "/arrangement/attachments/good/open":
                return ["data": ["attributes": ["attachment_url": "https://files.example/fixture.txt"]]]
            default: throw PlanningCenter.Problem(message: "Unexpected request")
            }
        }, download: { _ in downloads += 1; return data })
        check("pco.attachmentDownload", result.presentation?.ccli.songNumber == "1234567" && downloads == 1
              && calls.contains("POST /arrangement/attachments/good/open"))
        check("pco.attachmentPaginationAndRecovery", calls.contains("GET /page2") && result.notes.contains { $0.contains("Skipped broken.txt") })
        check("pco.attachmentSkipsUnsupportedAndRestricted", !calls.contains { $0.contains("/pdf/") || $0.contains("/blocked/") })
        let inline = await PlanningCenter.attachedSong(paths: ["/inline"], api: { _, _ in
            ["data": [row("inline", "fixture.txt", ["content": text])]]
        }, download: { _ in downloads += 1; return Data() })
        check("pco.attachmentInline", inline.presentation != nil && downloads == 1)
        let failure = await PlanningCenter.attachedSong(paths: ["/denied"], api: { _, _ in
            throw PlanningCenter.Problem(message: "Access denied")
        }, download: { _ in Data() })
        check("pco.attachmentFailureReported", failure.presentation == nil && failure.notes.first?.contains("Access denied") == true)

        let name = "PCO Attachment Test \(UUID().uuidString)"
        let arr: [String: Any] = ["name": "Sunday", "sequence": ["Chorus", "Verse 1", "Chorus"]]
        let (made, _) = PlanningCenter.songPresentation(name: name, song: [:], arrangement: arr, attachment: parsed, key: "D")
        check("pco.attachmentPlanSettings", made?.playKey == "D" && made?.arrangements.last?.groupIDs.count == 3 && made?.name == name)
        if let made {
            let (existing, note) = PlanningCenter.songPresentation(name: name, song: [:], arrangement: [:], attachment: nil, key: nil)
            check("pco.attachmentReimportKeepsLocal", existing?.id == made.id && note.contains("in the library"))
            Store.shared.delete(made.id)
        }
        let (lyrics, _) = PlanningCenter.songPresentation(name: name, song: ["author": "Arrangement Author"], arrangement: ["lyrics": "Verse 1\nArrangement fixture"], attachment: parsed, key: nil)
        check("pco.arrangementLyricsTakePriority", lyrics?.ccli.author == "Arrangement Author")
        if let lyrics { Store.shared.delete(lyrics.id) }
    }

    private static func pads(_ check: (String, Bool) -> Void) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pco-pads-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func media(_ name: String, kind: MediaKind = .audio) -> MediaRef {
            let url = folder.appendingPathComponent(name)
            // Empty placeholders test assignment only; they are never played.
            try? Data().write(to: url)
            return MediaRef(path: url.path, kind: kind)
        }
        let d = media("Warm Pad - D.mp3")
        let db = media("Pad - Db.mp3")
        let dm = media("Pad - Dm.mp3")
        let others = [db, dm, media("Recording D.mp3"), media("Pad - D.png", kind: .image)]
        var p = Presentation(name: "Pad Fixture", groups: [
            SlideGroup(name: "Verse 1", color: .white, slides: [.text("First fixture")]),
            SlideGroup(name: "Chorus", color: .white, slides: [.text("Second fixture")])
        ])
        let order = Arrangement(name: "Plan", groupIDs: [p.groups[1].id, p.groups[0].id])
        p.arrangements = [order]; p.arrangementID = order.id
        var attached = p
        let report = PlanningCenter.attachPad(to: &attached, key: "D", media: [d] + others)
        check("pco.padMatchesExactKey", attached.groups[1].slides[0].audio?.id == d.id && report.contains("Pad attached"))
        check("pco.padFirstInArrangement", attached.groups[0].slides[0].audio == nil && attached.groups[1].slides[0].audio?.loop == true)
        let kept = PlanningCenter.attachPad(to: &attached, key: "Db", media: [db])
        check("pco.padPreservesExistingAudio", attached.groups[1].slides[0].audio?.id == d.id && kept.contains("kept existing"))
        var minor = p
        _ = PlanningCenter.attachPad(to: &minor, key: "D minor", media: [d, dm])
        check("pco.padMinorDistinct", minor.groups[1].slides[0].audio?.id == dm.id)
        var sharp = p
        _ = PlanningCenter.attachPad(to: &sharp, key: "C♯", media: [db])
        check("pco.padEnharmonic", sharp.groups[1].slides[0].audio?.id == db.id)
        var missing = p
        let missingReport = PlanningCenter.attachPad(to: &missing, key: "E", media: [d] + others)
        check("pco.padMissingReported", missing == p && missingReport.contains("no pad for E"))
        let noKey = PlanningCenter.attachPad(to: &missing, key: nil, media: [d])
        check("pco.padMissingKey", missing == p && noKey.contains("no valid"))
        let duplicate = media("Other Pad D.wav")
        let ambiguous = PlanningCenter.attachPad(to: &missing, key: "D", media: [d, duplicate])
        check("pco.padAmbiguityReported", missing == p && ambiguous.contains("multiple pads"))
        var dedup = p
        _ = PlanningCenter.attachPad(to: &dedup, key: "D", media: [d, d])
        check("pco.padSameFileDeduplicated", dedup.groups[1].slides[0].audio?.id == d.id)
        var disabled = p
        disabled.groups[1].slides[0].enabled = false
        _ = PlanningCenter.attachPad(to: &disabled, key: "D", media: [d])
        check("pco.padSkipsDisabled", disabled.groups[0].slides[0].audio?.id == d.id && disabled.groups[1].slides[0].audio == nil)
        let gone = MediaRef(path: folder.appendingPathComponent("Missing Pad D.mp3").path, kind: .audio)
        let goneReport = PlanningCenter.attachPad(to: &missing, key: "D", media: [gone])
        check("pco.padMissingFileReported", missing == p && goneReport.contains("missing from disk"))
        let offName = "PCO Pads Off \(UUID().uuidString)"
        let (off, _) = PlanningCenter.songPresentation(name: offName, song: [:], arrangement: ["lyrics": "Verse 1\nFixture only"], key: "D")
        check("pco.padDefaultOff", off?.groups.first?.slides.first?.audio == nil)
        if let off { Store.shared.delete(off.id) }
    }
}
#endif
