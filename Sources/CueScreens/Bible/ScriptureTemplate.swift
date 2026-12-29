import Foundation

/// Independent verse and citation boxes on the same canvas used by SlideCanvas.
struct ScriptureTemplate: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var theme: Theme
    var citation: TextStyle
    var citationBox: Box

    static let presets: [ScriptureTemplate] = {
        var centered = Theme(name: "Centered")
        centered.textBox = Box(x: 150, y: 120, w: 1620, h: 720)
        centered.text.size = 82
        var credit = TextStyle()
        credit.size = 44
        credit.weight = 500
        credit.color = .refresh
        var reading = Theme(name: "Reading")
        reading.background = RGBA(r: 0.06, g: 0.17, b: 0.22)
        reading.textBox = Box(x: 160, y: 240, w: 1600, h: 720)
        reading.text.font = "Georgia"
        reading.text.hAlign = .leading
        reading.text.vAlign = .top
        reading.text.weight = 400
        reading.text.size = 76
        var heading = credit
        heading.hAlign = .leading
        heading.color = RGBA(r: 0.97, g: 0.81, b: 0.54)
        var lower = Theme(name: "Lower third")
        lower.background = .clear
        lower.textBox = Box(x: 110, y: 610, w: 1700, h: 305)
        lower.text.size = 58
        lower.text.hAlign = .leading
        lower.text.vAlign = .bottom
        var footer = credit
        footer.hAlign = .leading
        return [
            ScriptureTemplate(name: centered.name, theme: centered, citation: credit,
                              citationBox: Box(x: 150, y: 860, w: 1620, h: 120)),
            ScriptureTemplate(name: reading.name, theme: reading, citation: heading,
                              citationBox: Box(x: 160, y: 96, w: 1600, h: 112)),
            ScriptureTemplate(name: lower.name, theme: lower, citation: footer,
                              citationBox: Box(x: 110, y: 930, w: 1700, h: 90))
        ]
    }()

    func slide(text: String, label: String, translation: String) -> Slide {
        Slide(label: label, elements: [
            SlideElement(text: text, box: theme.textBox, style: theme.text),
            SlideElement(text: "\(label) \(translation)", box: citationBox, style: citation)
        ])
    }
}
