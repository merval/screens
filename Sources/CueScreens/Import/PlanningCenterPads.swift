import Foundation

extension PlanningCenter {
    struct PadKey: Hashable {
        var pitch: Int
        var minor: Bool
    }

    /// Full key tokens prevent D from matching Db or Dm. Enharmonic spellings share a pitch.
    static func padKeys(in text: String) -> Set<PadKey> {
        let text = text.replacingOccurrences(of: "♯", with: "#").replacingOccurrences(of: "♭", with: "b")
            .replacingOccurrences(of: "_", with: " ")
        let pattern = #"(?i)(?<![a-z0-9#])([a-g])([#b]?)(?:[ -]*(minor|major|min|maj|m))?(?![a-z0-9#])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return Set(regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            let note = ns.substring(with: match.range(at: 1)).uppercased() + ns.substring(with: match.range(at: 2)).lowercased()
            guard let pitch = Transpose.pitch(note) else { return nil }
            let quality = match.range(at: 3).location == NSNotFound ? "" : ns.substring(with: match.range(at: 3)).lowercased()
            return PadKey(pitch: pitch, minor: ["m", "min", "minor"].contains(quality))
        })
    }

    /// Adds an audio cue only; importing a plan never starts playback.
    static func attachPad(to presentation: inout Presentation, key: String?, media: [MediaRef]) -> String {
        guard let key, padKeys(in: key).count == 1, let wanted = padKeys(in: key).first else {
            return "Pad not attached: no valid Planning Center song key"
        }
        guard let first = presentation.ordered().first(where: { $0.slide.enabled }),
              let gi = presentation.groups.firstIndex(where: { $0.id == first.group.id }),
              let si = presentation.groups[gi].slides.firstIndex(where: { $0.id == first.slide.id }) else {
            return "Pad not attached: no enabled slide"
        }
        guard first.slide.audio == nil else { return "Pad not attached: kept existing slide audio" }
        var paths = Set<String>()
        let matches = media.filter { item in
            guard item.kind == .audio else { return false }
            let filename = item.url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ")
            guard filename.range(of: #"(?i)\bpads?\b"#, options: .regularExpression) != nil,
                  padKeys(in: filename) == [wanted] else { return false }
            return paths.insert(item.path).inserted
        }
        guard !matches.isEmpty else { return "Pad not attached: no pad for \(key) in the media library" }
        guard matches.count == 1, var pad = matches.first else { return "Pad not attached: multiple pads match \(key)" }
        guard FileManager.default.fileExists(atPath: pad.path) else { return "Pad not attached: \(pad.name) is missing from disk" }
        pad.loop = true
        pad.adjust?.end = .loop
        presentation.groups[gi].slides[si].audio = pad
        return "Pad attached for \(key): \(pad.name)"
    }
}
