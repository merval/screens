#if DEBUG
import SwiftUI

/// Prepare shared sample state once, before constructing any of the view's stored properties.
/// A Canvas refresh keeps edits until Xcode restarts its preview process.
@MainActor
enum PreviewSession {
    private static var prepared = false

    static func prepare() {
        guard PreviewRuntime.isActive, !prepared else { return }
        prepared = true
        let store = Store.shared
        let ui = UIState.shared
        ui.mode = .program
        ui.sidebar = .playlists
        ui.playlistID = store.show.playlists.first?.id
        ui.presentationID = PreviewLibrary.songID
        ui.selectedSlideID = PreviewLibrary.slideID
        ui.itemIndex = 2
        ui.inspector = .slide
        ui.monitorsOff = false
        ui.serviceOff = true
        ui.browserOff = true
        ui.cueStackPanel = false
        PreviewRuntime.preferences.set(false, forKey: "editorFull")
        Live.shared.showScreens = false
        Live.shared.slide = Live.Cue(presentationID: PreviewLibrary.songID, index: 0)
    }
}

/// Use this host for previews of views which reference Store.shared or UIState.shared.
struct ScreensPreview<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var ready = false

    var body: some View {
        Group {
            if PreviewRuntime.isActive {
                if ready { content() }
                else { ProgressView("Preparing sample library…") }
            } else {
                Text("Open this view in Xcode Canvas to use its sample library.")
            }
        }
        .defaultAppStorage(PreviewRuntime.preferences)
        .screensContentArea()
        .preferredColorScheme(.dark)
        .font(Signal.body)
        .foregroundStyle(Signal.ink)
        .tint(Signal.accent)
        .background(Signal.bg)
        .onAppear {
            PreviewSession.prepare()
            ready = true
        }
    }
}

/// The complete window is for layout work. Its toolbar and hardware/settings controls
/// are not interactive; the two Canvas controls choose the window state to inspect.
struct WorkspaceCanvasPreview: View {
    @Bindable var ui = UIState.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("Canvas · Sample library").font(Signal.bodySm).foregroundStyle(Signal.inkSubtle)
                Spacer()
                Button("Show window") { ui.mode = .operate }
                Button("Edit window") { ui.mode = .program }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            Hairline()
            MainView().allowsHitTesting(false)
        }
    }
}
#endif
