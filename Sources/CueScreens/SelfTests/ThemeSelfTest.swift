#if DEBUG
import Foundation

@MainActor
enum ThemeSelfTest {
    static func run(_ check: (String, Bool) -> Void) {
        let store = Store.shared
        let oldShow = store.show
        defer { store.editShow { $0 = oldShow } }
        var theme = Theme(name: "Theme test")
        theme.text.font = "Helvetica"
        theme.text.size = 64
        theme.textBox = .lowerThird
        store.editShow { $0.themes.append(theme) }

        var lyric = SlideElement(text: "Morning light\nA new day", box: Box(x: 20, y: 20, w: 600, h: 400), style: TextStyle())
        lyric.style?.font = "Courier"
        lyric.spans = [TextSpan(text: lyric.text, look: RunLook(bold: true, font: "Courier"))]
        lyric.fill = .black
        lyric.build = .off
        let picture = SlideElement(kind: .media, box: .safe, media: MediaRef(path: "/tmp/theme-picture.png", kind: .image))
        var slide = Slide.text("")
        slide.elements = [lyric, picture]
        slide.notes = "Keep these notes"
        slide.chords = "[C]Morning light"
        slide.actions = [.clear(.slide)]
        slide.autoAdvance = 8
        slide.enabled = false
        var secondBox = lyric
        secondBox.id = UUID()
        secondBox.box.y = 500
        var multi = Slide.text("")
        multi.elements = [lyric, secondBox]
        let inherited = Slide.text("Another morning")
        let group = SlideGroup(name: "Verse", color: .white, slides: [slide, inherited])
        let unused = SlideGroup(name: "Unused", color: .white, slides: [multi])
        var original = Presentation(name: "Theme regression", groups: [group, unused])
        original.arrangements = [Arrangement(name: "Short", groupIDs: [group.id, group.id])]
        original.arrangementID = original.arrangements[0].id
        original.streamThemeID = UUID()
        original.timeline = [SlideCue(slideID: slide.id, time: 1)]

        var keep = original
        keep.applyTheme(theme.id, formatting: .keep)
        var expectedKeep = original
        expectedKeep.themeID = theme.id
        check("themes.keepPreservesAllFormattingAndContent", keep == expectedKeep)
        check("themes.countCustomTextBoxes", keep.customLyricBoxCount == 3)
        check("themes.keepUpdatesInheritedText", keep.groups[0].slides[1].elements[0].textStyle(theme.text).font == theme.text.font)
        check("themes.keepRetainsOwnFont", keep.groups[0].slides[0].elements[0].textStyle(theme.text).font == "Courier")

        var replace = original
        replace.applyTheme(theme.id, formatting: .replace)
        let reset = replace.groups[0].slides[0].elements[0]
        check("themes.resetFontAndWordOverrides", reset.style == nil && reset.spans == nil && reset.fill == nil)
        check("themes.singleBoxFollowsThemePosition", reset.box == .safe)
        check("themes.preserveIndependentBuild", reset.build == lyric.build)
        check("themes.nonTextUntouched", replace.groups[0].slides[0].elements[1] == picture)
        let unusedBoxes = replace.groups[1].slides[0].elements
        check("themes.unusedGroupsAndDisabledSlidesReset", unusedBoxes.allSatisfy { $0.style == nil && $0.spans == nil })
        check("themes.multipleBoxesDoNotOverlap", unusedBoxes.map(\.box) == multi.elements.map(\.box))
        var expectedSlide = slide
        expectedSlide.elements[0] = reset
        check("themes.preserveSlideCuesNotesAndChords", replace.groups[0].slides[0] == expectedSlide)
        var expectedPresentation = original
        expectedPresentation.themeID = theme.id
        expectedPresentation.groups = replace.groups
        check("themes.preserveArrangementTimelineAndStreamTheme", replace == expectedPresentation)
        check("themes.fontComesFromTheme", reset.textStyle(theme.text).font == "Helvetica")
        theme.text.font = "Arial"
        check("themes.followsLaterThemeEdits", reset.textStyle(theme.text).font == "Arial")
        let roundTrip = try? JSONDecoder().decode(Presentation.self, from: JSONEncoder().encode(replace))
        check("themes.persistInheritance", roundTrip == replace)

        var follower = original
        follower.applyTheme(nil, formatting: .replace)
        store.setTypeTheme(.song, theme.id)
        check("themes.defaultResolvesForFollowers", store.baseTheme(for: follower).id == theme.id)
        let other = Theme(name: "Other default")
        store.editShow { $0.themes.append(other) }
        store.setTypeTheme(.song, other.id)
        check("themes.defaultChangesReachFollowers", store.baseTheme(for: follower).id == other.id)
        check("themes.defaultChangesKeepExplicitChoice", store.baseTheme(for: replace).id == theme.id)
        keep.applyTheme(theme.id, formatting: .replace)
        check("themes.reapplyCurrentThemeClearsOverrides", keep == replace)
        var empty = Presentation(name: "Empty")
        empty.applyTheme(nil, formatting: .replace)
        check("themes.emptySongSafe", empty.groups.isEmpty && empty.themeID == nil)

        // One application is one library edit, with all custom formatting restored by undo.
        store.update(original)
        let before = store.presentation(original.id)!
        store.undoManager.removeAllActions()
        store.undoManager.beginUndoGrouping()
        store.performOperatorEdit { store.update(replace) }
        store.undoManager.endUndoGrouping()
        let applied = store.presentation(original.id)!
        check("themes.accessibilityApplicationHasUndo", store.undoManager.canUndo)
        store.undoManager.undo()
        check("themes.undoRestoresFormattingAndTheme", store.presentation(original.id)?.groups == before.groups && store.presentation(original.id)?.themeID == before.themeID)
        store.undoManager.redo()
        check("themes.redoReappliesTheme", store.presentation(original.id)?.groups == applied.groups && store.presentation(original.id)?.themeID == theme.id)
        store.undoManager.removeAllActions()
        store.delete(original.id)
    }
}
#endif
