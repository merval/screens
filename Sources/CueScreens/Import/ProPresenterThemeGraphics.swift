import AppKit
import Foundation

/// Field mappings observed only in the user-supplied theme export. The raw
/// element is retained alongside its editable representation for later versions.
enum ProPresenterThemeGraphics {
    static func element(_ wire: PBMessage, sx: Double, sy: Double, notes: inout [String]) -> SlideElement? {
        guard let g = wire.message(1), g.complete else { return nil }
        let scale = min(sx, sy), bounds = g.message(3)
        let coordinates = [bounds?.message(1)?.double(1) ?? 0, bounds?.message(1)?.double(2) ?? 0,
                           bounds?.message(2)?.double(1) ?? 0, bounds?.message(2)?.double(2) ?? 0]
        guard coordinates.allSatisfy({ $0.isFinite && abs($0) < 1_000_000 }) else { return nil }
        let isText = (wire.int(4) ?? 3) != 1
        var element = SlideElement(kind: isText ? .text : .shape,
                                   box: Box(x: coordinates[0] * sx, y: coordinates[1] * sy,
                                            w: max(0, coordinates[2] * sx), h: max(0, coordinates[3] * sy)))
        if let id = g.message(1)?.string(1).flatMap(UUID.init(uuidString:)) { element.id = id }
        element.name = g.string(2) ?? ""
        element.rotation = finite(g.double(4)).truncatingRemainder(dividingBy: 360)
        element.opacity = min(1, max(0, finite(g.double(5), fallback: 1)))
        element.locked = g.bool(6) ?? false
        element.flipX = (g.int(15) ?? 0) & 1 != 0
        element.flipY = (g.int(15) ?? 0) & 2 != 0
        var graphic = GraphicStyle()
        graphic.sourceData = wire.sourceData
        if let path = g.message(8) {
            let vertices = path.messages(2).compactMap { node -> GraphicPath.Vertex? in
                let values = [node.message(1)?.double(1) ?? 0, node.message(1)?.double(2) ?? 0,
                              node.message(2)?.double(1) ?? 0, node.message(2)?.double(2) ?? 0,
                              node.message(3)?.double(1) ?? 0, node.message(3)?.double(2) ?? 0]
                guard values.allSatisfy({ $0.isFinite && abs($0) < 10000 }) else { return nil }
                return .init(x: values[0], y: values[1], inX: values[2], inY: values[3], outX: values[4], outY: values[5])
            }
            if !vertices.isEmpty { graphic.path = GraphicPath(vertices: vertices, closed: path.bool(1) ?? false) }
        }
        if let fill = g.message(9), fill.bool(4) == true {
            element.fill = fill.message(1).flatMap(color)
            if let gradient = fill.message(2) {
                let stops = gradient.messages(4)
                let colors = stops.enumerated().compactMap { i, stop -> GraphicGradient.Stop? in
                    guard let color = stop.message(1).flatMap(color) else { return nil }
                    let position = stop.double(2) ?? Double(i) / Double(max(1, stops.count - 1))
                    return .init(color: color, position: min(1, max(0, finite(position))))
                }
                graphic.gradient = GraphicGradient(stops: colors, angle: finite(gradient.double(2)), radial: gradient.int(1) == 1)
            }
            if let media = fill.message(3), let url = media.message(2) {
                let relative = url.message(4)?.string(2)
                let name = relative ?? url.string(1).flatMap { URL(string: $0)?.lastPathComponent }
                if let name, let key = assetKey(name) {
                    let ext = (name as NSString).pathExtension.lowercased()
                    let kind = MediaRef.from(url: URL(fileURLWithPath: name))?.kind ?? .image
                    var ref = MediaRef(path: key, kind: kind, loop: kind == .video || ext == "json", muted: true)
                    var adjust = MediaAdjust()
                    adjust.scaling = .stretch
                    let settings = media.message(6) ?? media.message(5)
                    let effects = settings?.message(1)?.messages(12) ?? []
                    var swaps: [ColorSwap] = []
                    for effect in effects {
                        if effect.string(3) == "Color Swap" {
                            let options = effect.messages(7)
                            let old = options.first { $0.string(1) == "Old Color" }?.message(5)?.message(1).flatMap(color)
                            let new = options.first { $0.string(1) == "New Color" }?.message(5)?.message(1).flatMap(color)
                            let tolerance = options.first { $0.string(1) == "Tolerance" }?.message(4)?.double(1) ?? 0.5
                            if let old, let new { swaps.append(ColorSwap(from: old, to: new, tolerance: min(1, max(0, finite(tolerance))))) }
                        } else { notes.append("\(element.title): retained an unrecognized media effect (\(effect.string(3) ?? "unnamed")) in its source data.") }
                    }
                    adjust.colorSwaps = swaps.isEmpty ? nil : swaps
                    if let rate = settings?.message(2)?.double(1), rate.isFinite && rate > 0 { adjust.speed = min(16, rate) }
                    ref.adjust = adjust
                    element.source = .media(ref)
                }
            }
        } else { element.fill = .clear }
        if let stroke = g.message(10), stroke.bool(5) == true {
            element.stroke = stroke.message(3).flatMap(color)
            element.strokeWidth = max(0, finite(stroke.double(2)) * scale)
        }
        if let shadow = g.message(11), shadow.bool(7) == true { element.dropShadow = self.shadow(shadow, scale: scale) }
        if let blur = g.message(12), blur.bool(1) == true { graphic.blur = max(0, finite(blur.double(2)) * scale) }
        if let transition = wire.messages(2).first?.message(5) {
            let name = transition.message(3)?.string(3) ?? "Cut"
            let known: [String: ObjectAnimation.Effect] = ["Cut": .cut, "Dissolve": .fade, "Iris": .iris, "Move In": .move, "Fade Black": .fadeBlack]
            if name == "Move In" { notes.append("\(element.title): Move In uses a horizontal entrance; its original direction is retained in source data.") }
            if let effect = known[name] {
                graphic.animation = ObjectAnimation(effect: effect, duration: max(0, finite(transition.double(1))),
                                                    direction: transition.message(3)?.messages(7).first?.message(6)?.int(1) ?? 0)
            } else { notes.append("\(element.title): retained the unrecognized \(name) build in its source data.") }
        }
        if isText, let text = g.message(13) {
            let attributed = text.data(5).flatMap(RTF.attributed)
            element.text = attributed.map(RTF.text) ?? text.data(5).map(RTF.plainText) ?? ""
            element.style = textStyle(text, scale: scale)
            if let attributed { element.spans = spans(attributed, style: element.style!, scale: scale, text: element.text) }
            let links = wire.messages(6)
            if let id = links.compactMap({ $0.message(2)?.message(1)?.string(1) }).first.flatMap(UUID.init(uuidString:)) {
                graphic.textSource = id
            } else if let timer = links.compactMap({ $0.message(3) ?? $0.message(9)?.message(2)?.message(2) }).first, let name = timer.string(2) {
                element.text = "{timer:\(name)}"; element.spans = nil
            } else if wire.has(6) { notes.append("\(element.title): linked text is preserved as text; its source connection needs configuration.") }
        }
        element.graphic = graphic
        return element
    }

    static func textStyle(_ text: PBMessage, scale: Double) -> TextStyle {
        var style = text.data(5).flatMap(RTF.attributed).flatMap { RTF.style($0, scale: scale) } ?? TextStyle()
        let attributes = text.message(3), font = attributes?.message(1)
        style.font = nonEmpty(font?.string(9)) ?? nonEmpty(font?.string(1)) ?? style.font
        if let size = positive(font?.double(2)), (size * scale).isFinite { style.size = min(10000, size * scale) }
        if let color = attributes?.message(3).flatMap(color) { style.color = color }
        if let name = font?.string(1) {
            style.weight = RTF.weight(named: name)
            style.italic = name.lowercased().contains("italic") || name.lowercased().contains("oblique")
        }
        switch text.int(6) ?? 0 { case 0: style.vAlign = .top; case 2: style.vAlign = .bottom; default: style.vAlign = .middle }
        switch attributes?.message(6)?.int(1) ?? 0 { case 1: style.hAlign = .trailing; case 2: style.hAlign = .center; default: style.hAlign = .leading }
        style.tracking = finite(attributes?.double(7)) * scale
        if let gradient = attributes?.message(14)?.message(1) {
            let stops = gradient.messages(4)
            let colors = stops.enumerated().compactMap { i, stop -> GraphicGradient.Stop? in
                guard let color = stop.message(1).flatMap(color) else { return nil }
                return .init(color: color, position: min(1, max(0, finite(stop.double(2), fallback: Double(i) / Double(max(1, stops.count - 1))))))
            }
            if !colors.isEmpty { style.importedGradient = GraphicGradient(stops: colors, angle: finite(gradient.double(2)), radial: gradient.int(1) == 1) }
        }
        if let shadow = text.message(4), shadow.bool(7) == true {
            style.shadow = true; style.shadowStyle = self.shadow(shadow, scale: scale)
        }
        return style
    }

    private static func spans(_ attributed: NSAttributedString, style: TextStyle, scale: Double, text: String) -> [TextSpan]? {
        var result: [TextSpan] = []
        let string = attributed.string as NSString
        attributed.enumerateAttributes(in: NSRange(location: 0, length: attributed.length)) { attributes, range, _ in
            var look = RunLook()
            if let font = attributes[.font] as? NSFont {
                look.bold = font.fontDescriptor.symbolicTraits.contains(.bold)
                look.italic = font.fontDescriptor.symbolicTraits.contains(.italic)
                look.scale = min(100, max(0.01, Double(font.pointSize) * scale / max(1, style.size)))
            }
            if let color = (attributes[.foregroundColor] as? NSColor)?.usingColorSpace(.sRGB) {
                look.color = RGBA(r: color.redComponent, g: color.greenComponent, b: color.blueComponent, a: color.alphaComponent)
            }
            look.underline = (attributes[.underlineStyle] as? NSNumber)?.intValue ?? 0 != 0
            look.strike = (attributes[.strikethroughStyle] as? NSNumber)?.intValue ?? 0 != 0
            result.append(TextSpan(text: string.substring(with: range), look: look))
        }
        return RichText.reconcile(result, to: text)
    }

    static func assetKey(_ path: String) -> String? {
        let parts = path.replacingOccurrences(of: "\\", with: "/").split(separator: "/").map(String.init)
        guard !parts.isEmpty, !parts.contains(".."), !path.hasPrefix("/"), !path.contains("\0") else { return nil }
        return "theme-asset://" + parts.filter { $0 != "." }.joined(separator: "/")
    }
    static func color(_ m: PBMessage) -> RGBA? {
        let c = (1...4).map { m.double($0) ?? 0 }
        guard c.allSatisfy({ $0.isFinite && (0...1).contains($0) }) else { return nil }
        return RGBA(r: c[0], g: c[1], b: c[2], a: c[3])
    }
    private static func shadow(_ m: PBMessage, scale: Double) -> TextShadow {
        var result = TextShadow()
        result.color = m.message(5).flatMap(color) ?? .black
        result.color.a *= min(1, max(0, finite(m.double(6), fallback: 1)))
        let angle = finite(m.double(2)) * .pi / 180, distance = finite(m.double(3)) * scale
        result.x = cos(angle) * distance; result.y = -sin(angle) * distance
        result.blur = max(0, finite(m.double(4)) * scale)
        return result
    }
    private static func finite(_ n: Double?, fallback: Double = 0) -> Double { n.flatMap { $0.isFinite ? $0 : nil } ?? fallback }
    private static func positive(_ n: Double?) -> Double? { n.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } }
    private static func nonEmpty(_ n: String?) -> String? { n.flatMap { $0.isEmpty ? nil : $0 } }
}
