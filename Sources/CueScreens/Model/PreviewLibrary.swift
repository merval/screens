#if DEBUG
import Foundation

/// Made-up content with stable IDs keeps bindings intact when Canvas refreshes a view.
enum PreviewLibrary {
    static let songID = UUID(uuidString: "E31303D0-3AC6-4AE6-91E3-B6CE3E306801")!
    static let slideID = UUID(uuidString: "E31303D0-3AC6-4AE6-91E3-B6CE3E306802")!

    static func make() -> (show: ShowConfig, presentations: [Presentation]) {
        var show = Defaults.show()
        for i in show.screens.indices { show.screens[i].output = .none }
        show.control.allowRemoteControl = false
        show.control.allowedHosts = []
        show.control.midiEnabled = false
        show.control.syncEnabled = false
        show.typeThemes = [PresentationKind.song.rawValue: show.themes[0].id]
        var profile = ShowProfile()
        for gate in ShowGate.allCases { profile.set(gate, .open) }
        show.showProfile = profile

        var first = Slide.text("Morning light across the sky\nA new day is beginning")
        first.id = slideID
        first.notes = "Begin gently, then build into the chorus."
        first.chords = "[C]Morning light across the [G]sky\n[Am]A new day is [F]beginning"
        let verse = SlideGroup(name: "Verse 1", color: SlideGroup.defaultColor(for: "Verse"), slides: [
            first, .text("We gather here with open hearts\nAnd share this moment together")
        ])
        let chorus = SlideGroup(name: "Chorus", color: SlideGroup.defaultColor(for: "Chorus"), slides: [
            .text("Let hope rise like the morning\nLet kindness lead the way"),
            .text("With every step we take today\nWe bring a little more light")
        ])
        var song = Presentation(id: songID, name: "Morning Light", groups: [verse, chorus])
        song.arrangements = [Arrangement(name: "Sunday", groupIDs: [verse.id, chorus.id, chorus.id])]
        song.arrangementID = song.arrangements[0].id
        song.key = "C"

        let welcome = Presentation(name: "Welcome", kind: .announcement, groups: [
            SlideGroup(name: "Welcome", color: .white, slides: [.text("Welcome\nThere is a place for you here")])
        ])
        let message = Presentation(name: "A Little More Light", kind: .message, groups: [
            SlideGroup(name: "Title", color: SlideGroup.defaultColor(for: "Title"), slides: [.text("A Little More Light\nSmall acts. Lasting change.")])
        ])
        let playlist = Playlist(name: "Sunday · Preview", items: [
            PlaylistItem(kind: .presentation(welcome.id)),
            PlaylistItem(kind: .header("Worship")),
            PlaylistItem(kind: .presentation(song.id)),
            PlaylistItem(kind: .header("Message")),
            PlaylistItem(kind: .presentation(message.id))
        ])
        show.playlists = [playlist]
        return (show, [welcome, song, message])
    }
}
#endif
