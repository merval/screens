import Foundation

enum ThemeFormatting: String, CaseIterable {
    case keep = "Keep custom formatting"
    case replace = "Apply theme to all lyrics"
}

extension Presentation {
    /// All groups are included, even ones outside the current arrangement. Text stays editable
    /// and follows the theme rather than receiving a frozen copy of its current font.
    mutating func applyTheme(_ id: UUID?, formatting: ThemeFormatting, fullLayout: Bool = false) {
        themeID = id
        guard formatting == .replace else { return }
        for g in groups.indices {
            for s in groups[g].slides.indices {
                // Multiple boxes may hold separate titles or columns. Giving them all the
                // theme's one box would overlap their words, so retain that slide's layout.
                let singleBox = groups[g].slides[s].elements.filter { $0.kind == .text }.count == 1
                for e in groups[g].slides[s].elements.indices where groups[g].slides[s].elements[e].kind == .text {
                    groups[g].slides[s].elements[e].style = nil
                    groups[g].slides[s].elements[e].spans = nil
                    if singleBox || fullLayout { groups[g].slides[s].elements[e].box = .safe }
                    groups[g].slides[s].elements[e].fill = nil
                }
            }
        }
    }

    var customLyricBoxCount: Int {
        groups.flatMap(\.slides).flatMap(\.elements).filter {
            $0.kind == .text && ($0.style != nil || $0.spans != nil || $0.box != .safe || $0.fill != nil)
        }.count
    }
}
