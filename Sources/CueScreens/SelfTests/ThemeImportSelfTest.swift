#if DEBUG
import Foundation

@MainActor
enum ThemeImportSelfTest {
    static func run(_ check: (String, Bool) -> Void) {
        // Original synthetic protobuf fixtures contain no imported text or artwork.
        func varint(_ value: UInt64) -> Data {
            var value = value, bytes = Data()
            repeat {
                var byte = UInt8(value & 127); value >>= 7
                if value > 0 { byte |= 128 }
                bytes.append(byte)
            } while value > 0
            return bytes
        }
        func field(_ n: Int, _ bytes: Data) -> Data { varint(UInt64(n * 8 + 2)) + varint(UInt64(bytes.count)) + bytes }
        func number(_ n: Int, _ value: Double) -> Data {
            var bits = value.bitPattern.littleEndian
            return varint(UInt64(n * 8 + 1)) + withUnsafeBytes(of: &bits) { Data($0) }
        }
        func string(_ n: Int, _ value: String) -> Data { field(n, Data(value.utf8)) }
        func textBox(_ width: Double, _ height: Double) -> Data {
            let bounds = field(1, number(1, 20) + number(2, 30)) + field(2, number(1, width) + number(2, height))
            let font = string(1, "Example-BoldItalic") + number(2, 36) + string(9, "Example")
            let attributes = field(1, font) + field(3, number(1, 1) + number(4, 1))
            let text = field(3, attributes) + Data([48, 2])
            return field(1, field(3, bounds) + field(13, text))
        }
        func layout(_ name: String, extra: Bool = false, width: Double = 960) -> Data {
            var base = field(1, textBox(800, 400))
            if extra { base += field(1, textBox(100, 100)) }
            base += field(6, number(1, width) + number(2, 540))
            base += field(5, number(3, 0.5) + number(4, 1))
            return field(3, field(1, base) + string(2, name))
        }
        do {
            let fixture = layout("Main") + layout("Small", extra: true)
            let report = try ProPresenterThemeImport.decode(fixture, name: "Example")
            check("themeImport.everyLayoutNamed", report.themes.map(\.name) == ["Example / Main", "Example / Small"])
            let theme = report.themes[0]
            check("themeImport.scaledBox", theme.textBox == Box(x: 40, y: 60, w: 1600, h: 800))
            check("themeImport.font", theme.text.font == "Example" && theme.text.size == 72 && theme.text.weight == 700 && theme.text.italic)
            check("themeImport.colorAlignment", theme.text.color == RGBA(r: 1, g: 0, b: 0) && theme.text.vAlign == .bottom && theme.text.hAlign == .leading)
            check("themeImport.solidBackground", theme.background == RGBA(r: 0, g: 0, b: 0.5))
            check("themeImport.preservesExtraBoxes", report.themes[1].layout?.elements.count == 2 && report.themes[1].layout?.textSlots.count == 2)
            let again = ProPresenterThemeImport.prepared(report.themes + [theme], existing: report.themes)
            check("themeImport.repeatImportSafe", Set(again.map(\.id)).count == 3 && !again.contains { t in report.themes.contains { $0.id == t.id } } &&
                  again.map(\.name) == ["Example / Main (2)", "Example / Small (2)", "Example / Main (3)"])
            let restored = try JSONDecoder().decode([Theme].self, from: JSONEncoder().encode(report.themes))
            check("themeImport.persistence", restored == report.themes)
            check("themeImport.rejectsUnrelated", (try? ProPresenterThemeImport.decode(Data("Unrelated".utf8), name: "Bad")) == nil)
            check("themeImport.rejectsTruncated", (try? ProPresenterThemeImport.decode(fixture.dropLast(), name: "Bad")) == nil)
            let invalid = try ProPresenterThemeImport.decode(layout("Bad", width: .nan), name: "Invalid")
            check("themeImport.rejectsNonfinite", invalid.themes.isEmpty && !invalid.notes.isEmpty)

            let fm = FileManager.default
            let tmp = fm.temporaryDirectory.appendingPathComponent("screens-theme-test-\(UUID())")
            try fm.createDirectory(at: tmp.appendingPathComponent("Example"), withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: tmp) }
            let file = tmp.appendingPathComponent("Example/Theme")
            try fixture.write(to: file)
            let folder = try ProPresenterThemeImport.read(tmp)
            let direct = try ProPresenterThemeImport.read(file)
            check("themeImport.folderAndThemeFile", folder.themes.map(\.name) == report.themes.map(\.name) && direct.themes.map(\.name) == report.themes.map(\.name))
            let archive = tmp.appendingPathComponent("Example.protheme")
            let zip = Process()
            zip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            zip.arguments = ["-c", "-k", tmp.appendingPathComponent("Example").path, archive.path]
            try zip.run(); zip.waitUntilExit()
            let exported = try ProPresenterThemeImport.read(archive)
            check("themeImport.archive", zip.terminationStatus == 0 && exported.themes.map(\.name) == report.themes.map(\.name))
            try fm.createDirectory(at: tmp.appendingPathComponent("Broken"), withIntermediateDirectories: true)
            try Data([255]).write(to: tmp.appendingPathComponent("Broken/Theme"))
            let partial = try ProPresenterThemeImport.read(tmp)
            check("themeImport.partialFailureReported", partial.themes.count == 2 && partial.notes.contains { $0.contains("Broken") })
            if let sample = ProcessInfo.processInfo.environment["CUESCREENS_THEMEIMPORT_SAMPLE"] {
                let actual = try ProPresenterThemeImport.read(URL(fileURLWithPath: sample))
                check("themeImport.userSample", !actual.themes.isEmpty && (try? JSONEncoder().encode(actual.themes)) != nil)
                print("Theme sample: \(actual.themes.count) supported layouts; \(actual.notes.count) review notes")
            }
        } catch {
            check("themeImport.completed", false)
            print("Theme import self-test: \(error)")
        }
    }
}
#endif
