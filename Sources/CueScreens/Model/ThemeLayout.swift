import Foundation

/// Theme objects stay in drawing order. Text slots receive the presentation's text
/// boxes in order; unassigned objects retain their own words (captions and labels).
struct ThemeLayout: Codable, Hashable {
    var elements: [SlideElement]
    var textSlots: [UUID]
    /// The user's original layout, including fields this version cannot interpret.
    /// This is data only; imports never run embedded commands or integrations.
    var sourceData: Data? = nil
}

struct GraphicGradient: Codable, Hashable {
    struct Stop: Codable, Hashable { var color: RGBA; var position: Double }
    var stops: [Stop]
    var angle: Double
    var radial = false
}

struct GraphicPath: Codable, Hashable {
    struct Vertex: Codable, Hashable {
        var x: Double; var y: Double
        var inX: Double; var inY: Double
        var outX: Double; var outY: Double
    }
    var vertices: [Vertex]
    var closed: Bool
}

struct ObjectAnimation: Codable, Hashable {
    enum Effect: String, Codable { case cut, fade, iris, move, fadeBlack }
    var effect: Effect
    var duration: Double
    var delay: Double = 0
    var direction: Int = 0
}

struct GraphicStyle: Codable, Hashable {
    var path: GraphicPath? = nil
    var gradient: GraphicGradient? = nil
    var animation: ObjectAnimation? = nil
    var textSource: UUID? = nil
    var blur: Double = 0
    /// Source fields are retained even when an effect cannot be rendered yet.
    var sourceData: Data? = nil
}

struct ColorSwap: Codable, Hashable {
    var from: RGBA
    var to: RGBA
    var tolerance: Double
}

extension Theme {
    /// Projection is read-only: changing a theme updates all presentations using it,
    /// without baking placeholder words or artwork into their editable slide content.
    func elements(for slide: Slide) -> [SlideElement] {
        guard let layout else { return slide.elements }
        let words = slide.elements.filter { $0.kind == .text }
        // A deliberately blank slide stays blank; title cards can still use static artwork.
        var used = Set<UUID>()
        var objects = layout.elements.map { object -> SlideElement in
            var object = object
            if object.id == layout.textSlots.first {
                object.box = textBox
                object.style = text
            }
            guard let slot = layout.textSlots.firstIndex(of: object.id), slot < words.count else { return object }
            let content = words[slot]
            used.insert(content.id)
            // Keep custom formatting and layout until the operator explicitly resets it.
            if content.style != nil || content.spans != nil || content.box != .safe || content.fill != nil {
                return content
            }
            object.text = content.text
            object.spans = nil
            object.build = content.build ?? object.build
            return object
        }
        // Do not show sample text in unfilled presentation slots.
        for i in objects.indices where layout.textSlots.contains(objects[i].id) {
            if let slot = layout.textSlots.firstIndex(of: objects[i].id), slot >= words.count {
                objects[i].text = ""; objects[i].spans = nil
            }
        }
        // Linked artwork text repeats the assigned source words while keeping its
        // own outline, placement and type styling. Resolve chains without cycles.
        let byID = Dictionary(zip(layout.elements, objects).map { ($0.0.id, $0.1) }, uniquingKeysWith: { first, _ in first })
        for i in objects.indices where objects[i].graphic?.textSource != nil {
            var source = objects[i], visited: Set<UUID> = [source.id]
            while let id = source.graphic?.textSource, visited.insert(id).inserted, let next = byID[id] { source = next }
            if source.graphic?.textSource == nil { objects[i].text = source.text; objects[i].spans = nil }
        }
        objects += slide.elements.filter { $0.kind != .text || !used.contains($0.id) }
        return objects
    }

    mutating func mapPaths(_ f: (String) -> String) {
        media.mapPaths(f)
        guard var layout else { return }
        for i in layout.elements.indices { layout.elements[i].mapPaths(f) }
        self.layout = layout
    }
}
