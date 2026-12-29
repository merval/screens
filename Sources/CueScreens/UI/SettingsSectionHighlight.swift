import Foundation

/// Each navigation has its own identity, including repeated visits to the same section.
struct SettingsSectionRequest: Equatable {
    let id: UUID
    let section: SettingsView.GeneralSection

    init(section: SettingsView.GeneralSection) {
        id = UUID()
        self.section = section
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: ":", maxSplits: 1)
        guard let name = parts.first, let section = SettingsView.GeneralSection(rawValue: String(name)) else { return nil }
        self.section = section
        if parts.count == 2 {
            guard let id = UUID(uuidString: String(parts[1])) else { return nil }
            self.id = id
        } else {
            // Consume requests saved by earlier builds, which stored only the section name.
            id = UUID()
        }
    }

    var rawValue: String { section.rawValue + ":" + id.uuidString }
}

struct SettingsSectionHighlight {
    private(set) var request: SettingsSectionRequest?

    mutating func show(_ request: SettingsSectionRequest) { self.request = request }

    /// A cancelled timeout from an earlier visit must not clear the current highlight.
    mutating func clear(ifMatching id: UUID) {
        if request?.id == id { request = nil }
    }

    mutating func clear() { request = nil }
}
