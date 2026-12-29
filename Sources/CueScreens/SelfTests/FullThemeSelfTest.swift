#if DEBUG
import AppKit
import Foundation
import CoreImage
import SwiftUI

@MainActor
enum FullThemeSelfTest {
    static func run(_ check: (String, Bool) -> Void) {
        var main = SlideElement(text: "Main placeholder", box: Box(x: 100, y: 100, w: 1500, h: 500), style: TextStyle())
        var second = SlideElement(text: "Secondary placeholder", box: Box(x: 100, y: 700, w: 1500, h: 200), style: TextStyle())
        let caption = SlideElement(text: "Static caption", box: Box(x: 40, y: 10, w: 400, h: 60), style: TextStyle())
        var shape = SlideElement(kind: .shape, box: .full, fill: RGBA(r: 0.1, g: 0.2, b: 0.3))
        shape.graphic = GraphicStyle()
        shape.graphic?.gradient = GraphicGradient(stops: [.init(color: .black, position: 0), .init(color: .white, position: 1)], angle: 0)
        main.style?.size = 120; second.style?.size = 50
        var theme = Theme(name: "Complete layout", text: main.style!, textBox: main.box, background: .clear)
        theme.layout = ThemeLayout(elements: [shape, main, caption, second], textSlots: [main.id, second.id], sourceData: Data([1, 2, 3]))
        var slide = Slide()
        slide.elements = [SlideElement(text: "First presentation box"), SlideElement(text: "Second presentation box")]
        let before = slide
        let rendered = theme.elements(for: slide)
        check("fullTheme.orderAndAllTextBoxes", rendered.map(\.id) == [shape.id, main.id, caption.id, second.id] && rendered.map(\.text) == ["", "First presentation box", "Static caption", "Second presentation box"])
        check("fullTheme.projectionDoesNotMutateContent", slide == before && theme.layout?.elements[1].text == "Main placeholder")
        check("fullTheme.perBoxFormatting", rendered[1].style?.size == 120 && rendered[3].style?.size == 50 && rendered[3].box == second.box)
        var linked = caption
        linked.graphic = GraphicStyle(); linked.graphic?.textSource = main.id
        var layeredTheme = theme; layeredTheme.layout?.elements[2] = linked
        let layered = layeredTheme.elements(for: slide)
        check("fullTheme.linkedTextKeepsOwnStyle", layered[2].text == slide.elements[0].text && layered[2].box == caption.box && layered[2].style == caption.style)
        var custom = slide
        custom.elements[0].style = TextStyle(); custom.elements[0].style?.font = "Courier"
        custom.elements[0].box = .lowerThird
        check("fullTheme.keepCustomFormatting", theme.elements(for: custom)[1] == custom.elements[0])
        var presentation = Presentation(name: "Template test", groups: [SlideGroup(name: "Section", color: .white, slides: [custom])])
        presentation.applyTheme(theme.id, formatting: .replace, fullLayout: true)
        check("fullTheme.replaceUsesAllTemplateSlots", presentation.groups[0].slides[0].elements.allSatisfy { $0.box == .safe && $0.style == nil } &&
              theme.elements(for: presentation.groups[0].slides[0])[3].box == second.box)
        var oneBox = Slide.text("One box")
        check("fullTheme.noPlaceholderLeak", !theme.elements(for: oneBox).contains { $0.text.contains("placeholder") } && theme.elements(for: oneBox).contains { $0.text == "Static caption" })
        oneBox.elements.append(SlideElement(kind: .shape, box: .lowerThird, fill: .white))
        check("fullTheme.preserveSlideArtwork", theme.elements(for: oneBox).last == oneBox.elements.last)
        do {
            let data = try JSONEncoder().encode(theme)
            let copy = try JSONDecoder().decode(Theme.self, from: data)
            check("fullTheme.roundTrip", copy == theme && copy.layout?.sourceData == Data([1, 2, 3]))
            let legacy = try JSONDecoder().decode(Theme.self, from: Data("{\"name\":\"Legacy\"}".utf8))
            check("fullTheme.legacyCompatible", legacy.layout == nil && legacy.name == "Legacy")
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("screens-full-theme-test-\(UUID())")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let original = root.appendingPathComponent("original.png")
            let image = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { rect in NSColor.red.setFill(); rect.fill(); return true }
            let representation = NSBitmapImageRep(data: image.tiffRepresentation!)!
            try representation.representation(using: .png, properties: [:])!.write(to: original)
            let key = "theme-asset://Media/Assets/original.png"
            shape.source = .media(MediaRef(path: key, kind: .image))
            theme.layout?.elements[0] = shape
            var report = ProPresenterThemeImport.Report(themes: [theme], assets: [key: original])
            let installed = try ProPresenterThemeImport.install(report, in: root.appendingPathComponent("Library"), existing: [])
            var paths: [String] = []
            var imported = installed[0]; imported.mapPaths { paths.append($0); return $0 }
            check("fullTheme.assetsCopied", paths.count == 1 && paths[0] != original.path && FileManager.default.contentsEqual(atPath: original.path, andPath: paths[0]))
            try FileManager.default.removeItem(at: original)
            check("fullTheme.assetsIndependent", FileManager.default.fileExists(atPath: paths[0]))
            imported.mapPaths { $0 == paths[0] ? "/relinked/asset.png" : $0 }
            if case .media(let media)? = imported.layout?.elements[0].source { check("fullTheme.assetRemapping", media.path == "/relinked/asset.png") }
            report.assets[key] = root.appendingPathComponent("unreadable.png")
            check("fullTheme.copyFailureAborts", (try? ProPresenterThemeImport.install(report, in: root.appendingPathComponent("Failed"), existing: [])) == nil)
            var renderTheme = installed[0]; renderTheme.layout?.elements[0].source = nil
            func picture<V: View>(_ content: V) -> CGImage? {
                let renderer = ImageRenderer(content: content)
                renderer.scale = 0.1
                return renderer.cgImage
            }
            let canvas = picture(SlideCanvas(slide: slide, theme: renderTheme))
            let overlay = picture(OverlaySlideCanvas(slide: slide, theme: renderTheme))
            check("fullTheme.canvasAndOutputAgree", canvas != nil && overlay != nil && canvas!.dataProvider?.data == overlay!.dataProvider?.data)
            var adjustment = MediaAdjust()
            adjustment.colorSwaps = [ColorSwap(from: RGBA(r: 1, g: 0, b: 0), to: RGBA(r: 0, g: 1, b: 0), tolerance: 0.1)]
            let swapped = MediaFilter.apply(CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1)), adjustment, into: CGSize(width: 1, height: 1))
            var pixel = [UInt8](repeating: 0, count: 4)
            MediaFilter.context.render(swapped, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            check("fullTheme.colorSwapRenders", pixel[0] < 10 && pixel[1] > 245 && pixel[2] < 10 && pixel[3] > 245)
            let snapshot = OverlaySnapshot(slide: ShownSlide(slide: slide, theme: renderTheme, start: Date()), defaultTheme: renderTheme)
            var animated = snapshot
            var animation = GraphicStyle(); animation.animation = ObjectAnimation(effect: .fade, duration: 2)
            animated.slide?.theme.layout?.elements[0].graphic = animation
            check("fullTheme.outputTracksObjectBuilds", animated.movingUntil != nil)
            if let sample = ProcessInfo.processInfo.environment["CUESCREENS_THEMEIMPORT_SAMPLE"] {
                let actual = try ProPresenterThemeImport.read(URL(fileURLWithPath: sample))
                check("fullTheme.buildTimingCompatibilityDisclosed", actual.notes.contains { $0.contains("slide-start timing") })
                check("fullTheme.sampleEveryObject", actual.themes.compactMap(\.layout).reduce(0) { $0 + $1.elements.count } == 918)
                check("fullTheme.sampleMediaInventory", actual.assets.count == 21 && actual.missingAssets.count == 31)
                let animations = actual.assets.values.filter { $0.pathExtension == "json" }
                var renderedAnimations = 0
                for file in animations {
                    let ref = MediaRef(path: file.path, kind: .image)
                    if let frame = ThemeLottieFrames.shared.image(ref, time: 0.6, size: CGSize(width: 128, height: 128)),
                       let bytes = frame.dataProvider?.data, (bytes as Data).contains(where: { $0 != 0 }) { renderedAnimations += 1 }
                }
                check("fullTheme.sampleAnimatedArtworkRenders", renderedAnimations == animations.count && renderedAnimations == 11)
                print("Full theme sample: \(actual.themes.count) layouts, \(actual.themes.compactMap(\.layout).reduce(0) { $0 + $1.elements.count }) objects, \(actual.assets.count) assets, \(actual.missingAssets.count) missing, \(actual.notes.count) notes")
                for note in actual.notes.prefix(8) { print("Theme note: \(note)") }
            }
        } catch { check("fullTheme.completed", false); print("Full theme test: \(error)") }
    }
}
#endif
