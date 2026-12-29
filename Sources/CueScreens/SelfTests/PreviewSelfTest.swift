#if DEBUG
import AppKit
import SwiftUI

/// Runs in the same isolated mode as Canvas:
/// XCODE_RUNNING_FOR_PREVIEWS=1 CUESCREENS_PREVIEWTEST=<report.json>.
@MainActor
enum PreviewSelfTest {
    static func runIfAsked() {
        guard let path = ProcessInfo.processInfo.environment["CUESCREENS_PREVIEWTEST"] else { return }
        Task { @MainActor in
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

            let directory = URL(fileURLWithPath: path).deletingLastPathComponent().appendingPathComponent("previews")
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            @MainActor func capture(_ name: String, size: CGSize, @ViewBuilder content: @escaping () -> some View) async {
                let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = NSHostingView(rootView: ScreensPreview(content: content))
                window.orderFront(nil)
                try? await Task.sleep(nanoseconds: 700_000_000)
                let url = directory.appendingPathComponent(name + ".png")
                if let view = window.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                    view.cacheDisplay(in: view.bounds, to: bitmap)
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
            results["failed"] = results.filter { ($0.value as? Bool) == false }.map(\.key).sorted()
            if let data = try? JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys]) {
                try? data.write(to: URL(fileURLWithPath: path))
            }
            NSApp.terminate(nil)
        }
    }
}
#endif
