#if DEBUG
import AppKit
import SwiftUI

/// Runs in the same isolated mode as Canvas:
/// XCODE_RUNNING_FOR_PREVIEWS=1 CUESCREENS_PREVIEWTEST=<report.json>.
@MainActor
enum PreviewSelfTest {
    static func checkWindowLayout() async -> [String: Bool] {
        var results: [String: Bool] = [:]
        func check(_ name: String, _ ok: Bool) { results[name] = ok }
        // Measure pane separation in a native hosting window at both sidebar extremes.
        for (name, sizing, width, minimum) in [
            ("fixed", ScreensSidebarSizing.fixed(220), CGFloat(1120), CGFloat(0)),
            ("design-minimum", .resizable(minimum: 240, ideal: 290, maximum: 360), 980, 700),
            ("design-default", .resizable(minimum: 240, ideal: 290, maximum: 360), 1320, 700),
            ("design-wide-sidebar", .resizable(minimum: 360, ideal: 360, maximum: 360), 1320, 700)
        ] {
            let probes = LayoutProbeStore()
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 620),
                                  styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView:
                ScreensSidebarLayout(sizing: sizing, detailMinimumWidth: minimum) {
                    Color.clear.background(LayoutProbe(name: "sidebar", store: probes))
                } detail: {
                    Color.clear.background(LayoutProbe(name: "detail", store: probes))
                }.screensWindowRoot()
            )
            window.orderFront(nil)
            try? await Task.sleep(nanoseconds: 100_000_000)
            window.contentView?.layoutSubtreeIfNeeded()
            if let host = window.contentView,
               let sidebar = probes.views["sidebar"], let detail = probes.views["detail"] {
                let left = sidebar.convert(sidebar.bounds, to: host)
                let right = detail.convert(detail.bounds, to: host)
                check("layout.\(name).separatePanes", left.maxX <= right.minX + 1)
                check("layout.\(name).contained", left.minX >= 0 && right.maxX <= host.bounds.width + 1)
                check("layout.\(name).detailMinimum", right.width >= minimum - 1)
                check("layout.\(name).sidebarWidth", name == "fixed" ? abs(left.width - 220) < 1 : (239...361).contains(left.width))
            } else { check("layout.\(name).probes", false) }
            window.close()
        }
        let insetProbes = LayoutProbeStore()
        let insetHost = NSHostingView(rootView: Color.clear
            .background(LayoutProbe(name: "inset", store: insetProbes))
            .screensContentArea().screensWindowRoot())
        insetHost.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
        insetHost.layoutSubtreeIfNeeded()
        if let probe = insetProbes.views["inset"] {
            let bounds = probe.convert(probe.bounds, to: insetHost)
            check("layout.insetAppliedOnce", abs(bounds.width - 98) < 1 && abs(bounds.minX - 1) < 1)
        } else { check("layout.insetAppliedOnce", false) }

        return results
    }

    static func checkDesignSelection() async -> [String: Bool] {
        guard PreviewRuntime.isActive else { return ["navigation.isolatedRuntime": false] }
        let store = Store.shared
        let design = DesignWindow.shared
        let previousPick = design.pick
        let previousLiveLook = store.show.lookID
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1320, height: 860),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView:
            ScreensSidebarLayout(sizing: .fixed(240), detailMinimumWidth: 700) {
                LooksSidebar()
            } detail: {
                LooksPage()
            }.screensWindowRoot().frame(width: 1320, height: 860)
        )
        window.setContentSize(CGSize(width: 1320, height: 860))
        window.orderFront(nil)
        try? await Task.sleep(nanoseconds: 100_000_000)
        let windowCount = NSApp.windows.filter(\.isVisible).count
        var results: [String: Bool] = [:]
        for (name, pick) in [
            ("look", DesignWindow.Pick.look(store.show.looks.first?.id)),
            ("theme", .themes(store.show.themes.first?.id)),
            ("stage", .stage(store.show.stageLayouts.first?.id)),
            ("lower-third", .lowerThird(store.show.lowerThirds.first?.id))
        ] {
            design.select(pick)
            try? await Task.sleep(nanoseconds: 100_000_000)
            window.contentView?.layoutSubtreeIfNeeded()
            results["navigation.\(name).selected"] = design.pick == pick.resolved
            results["navigation.\(name).sameWindow"] = window.isVisible && NSApp.windows.filter(\.isVisible).count == windowCount
        }
        results["navigation.liveLookUnchanged"] = store.show.lookID == previousLiveLook
        design.pick = previousPick
        window.close()
        return results
    }

    static func runIfAsked() {
        guard let path = ProcessInfo.processInfo.environment["CUESCREENS_PREVIEWTEST"] else { return }
        Task { @MainActor in
            await run(reportPath: path)
            NSApp.terminate(nil)
        }
    }

    static func run(reportPath path: String) async {
        var results: [String: Any] = [:]
        func check(_ name: String, _ ok: Bool) { results[name] = ok }
        let store = Store.shared
        PreviewSession.prepare()
        check("previews.detectCanvas", PreviewRuntime.isActive)
        check("previews.isolatedStore", store.isPreview && store.root == PreviewRuntime.libraryURL)
        check("previews.noLibraryLock", !Store.readOnly && !Store.openedWithoutSaving)
        check("previews.isolatedPreferences", PreviewRuntime.preferences !== UserDefaults.standard)
        check("previews.sampleSong", store.presentation(PreviewLibrary.songID)?.groups.first?.slides.first?.id == PreviewLibrary.slideID)
        check("previews.samplePlaylist", store.show.playlists.first?.items.contains { $0.kind == .presentation(PreviewLibrary.songID) } == true)
        check("previews.outputsOff", store.show.screens.allSatisfy { $0.output == .none })
        let controls = store.show.control
        check("previews.servicesOff", !controls.midiEnabled && !controls.syncEnabled && !controls.allowRemoteControl
              && !controls.httpEnabled && !controls.proPresenterAPIEnabled && !controls.rossTalkEnabled
              && !controls.tcpEnabled && !controls.udpEnabled && !controls.oscEnabled)
        let beforeCue = Live.shared.slide
        Live.shared.perform(.clearAll)
        check("previews.cuesDoNotRun", Live.shared.slide == beforeCue)
        let beforeSync = OutputWindows.syncCount
        OutputWindows.shared.sync(force: true)
        check("previews.outputsDoNotOpen", OutputWindows.syncCount == beforeSync)

        var song = store.presentation(PreviewLibrary.songID)!
        song.name = "Edited only in Canvas"
        store.update(song)
        store.saveNow()
        store.load()
        check("previews.editsStayInMemory", store.presentation(song.id)?.name == song.name)
        check("previews.noLibraryFilesCreated", !FileManager.default.fileExists(atPath: store.root.path))
        // A second store never loads a stale Canvas session from disk.
        let fresh = Store(preview: true)
        check("previews.freshSampleOnRestart", fresh.presentation(song.id)?.name == "Morning Light")

        for (name, passed) in await checkWindowLayout() { check(name, passed) }
        for (name, passed) in await checkDesignSelection() { check(name, passed) }

        let directory = URL(fileURLWithPath: path).deletingLastPathComponent().appendingPathComponent("previews")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        @MainActor func capture(_ name: String, size: CGSize, @ViewBuilder content: @escaping () -> some View) async {
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: ScreensPreview(content: content)
                    .frame(width: size.width, height: size.height))
            window.setContentSize(size)
            window.orderFront(nil)
            try? await Task.sleep(nanoseconds: 700_000_000)
            let url = directory.appendingPathComponent(name + ".png")
            if let view = window.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: bitmap)
                check("previews.size.\(name)", abs(view.bounds.width - size.width) < 1 && abs(view.bounds.height - size.height) < 1)
                try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
            }
            check("previews.render.\(name)", FileManager.default.fileExists(atPath: url.path))
            window.close()
        }
        await capture("planning-center-connected", size: CGSize(width: 560, height: 600)) { PlanningCenterImport(preview: .connected) }
        await capture("planning-center-not-connected", size: CGSize(width: 560, height: 850)) { PlanningCenterImport(preview: .notConnected) }
        await capture("planning-center-credentials-unavailable", size: CGSize(width: 560, height: 650)) { PlanningCenterImport(preview: .credentialsUnavailable) }
        await capture("workspace", size: CGSize(width: 1560, height: 940)) { WorkspaceCanvasPreview() }
        await capture("editor", size: CGSize(width: 1280, height: 820)) { EditorView(presentationID: PreviewLibrary.songID) }
        await capture("song-arrangement", size: CGSize(width: 1000, height: 640)) { SlideGrid(presentationID: PreviewLibrary.songID) }
        await capture("song-arrangement-narrow", size: CGSize(width: 580, height: 640)) { SlideGrid(presentationID: PreviewLibrary.songID) }
        await capture("theme-chooser", size: CGSize(width: 580, height: 640)) {
            ThemeChooser(presentation: store.binding(PreviewLibrary.songID), close: {})
        }
        await capture("theme-designer", size: CGSize(width: 1080, height: 760)) { ThemeEditor(theme: store.showBinding.themes[0]) }
        await capture("stage-layout", size: CGSize(width: 1160, height: 760)) { StageLayoutEditor(layout: store.showBinding.stageLayouts[0]) }
        for (name, size) in [("minimum", CGSize(width: 980, height: 620)), ("default", CGSize(width: 1320, height: 860))] {
            for (kind, pick) in [
                ("theme", DesignWindow.Pick.themes(store.show.themes.first?.id)),
                ("look", .look(store.show.looks.first?.id)),
                ("stage", .stage(store.show.stageLayouts.first?.id)),
                ("lower-third", .lowerThird(store.show.lowerThirds.first?.id))
            ] {
                DesignWindow.shared.pick = pick
                await capture("design-\(kind)-\(name)", size: size) { DesignView().screensWindowRoot() }
            }
        }
        var objectTheme = Theme(name: "Object layout preview")
        let title = SlideElement(text: "Welcome\nSample announcement")
        objectTheme.layout = ThemeLayout(elements: [title], textSlots: [title.id])
        store.show.themes.append(objectTheme)
        DesignWindow.shared.pick = .themes(objectTheme.id)
        await capture("design-object-theme-minimum", size: CGSize(width: 980, height: 620)) { DesignView().screensWindowRoot() }
        PreviewRuntime.preferences.set("general", forKey: "settingsPage")
        await capture("settings-minimum", size: CGSize(width: 1120, height: 640)) { SettingsView().screensWindowRoot() }
        await capture("settings-default", size: CGSize(width: 1220, height: 840)) { SettingsView().screensWindowRoot() }
        await capture("screen-setup-minimum", size: CGSize(width: 860, height: 640)) { ScreensPane { ScreenSetupView() }.screensWindowRoot() }
        await capture("screen-setup-default", size: CGSize(width: 1040, height: 820)) { ScreensPane { ScreenSetupView() }.screensWindowRoot() }
        await capture("theme-editor-sheet", size: CGSize(width: 1002, height: 702)) {
            ThemeEditorSheet(themeID: store.show.themes[0].id, close: {})
        }
        await capture("object-theme-editor-sheet", size: CGSize(width: 1002, height: 702)) {
            ThemeEditorSheet(themeID: objectTheme.id, close: {})
        }
        await capture("all-screen-settings-sheet", size: CGSize(width: 982, height: 722)) {
            AllScreenSettingsSheet(close: {})
        }
        var media = MediaRef(path: directory.appendingPathComponent("missing-fixture.png").path, kind: .image)
        await capture("media-editor-missing-image", size: CGSize(width: 902, height: 622)) {
            MediaEditorSheet(media: Binding(get: { media }, set: { media = $0 }))
        }
        results["failed"] = results.filter { ($0.value as? Bool) == false }.map(\.key).sorted()
        if let data = try? JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: URL(fileURLWithPath: path))
        }
    }
}
@MainActor
private final class LayoutProbeStore {
    var views: [String: NSView] = [:]
}

private struct LayoutProbe: NSViewRepresentable {
    let name: String
    let store: LayoutProbeStore

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        store.views[name] = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
#endif
