import SwiftUI

/// A pane owns its rendering boundary, while its editor owns scrolling.
struct ScreensPane<Content: View>: View {
    var minimumWidth: CGFloat = 0
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .frame(minWidth: minimumWidth, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
    }
}

enum ScreensSidebarSizing {
    case fixed(CGFloat)
    case resizable(minimum: CGFloat, ideal: CGFloat, maximum: CGFloat)
}

/// Settings keeps a fixed sidebar; design tools retain their native draggable divider.
struct ScreensSidebarLayout<Sidebar: View, Detail: View>: View {
    var sizing: ScreensSidebarSizing
    var detailMinimumWidth: CGFloat = 0
    @ViewBuilder var sidebar: () -> Sidebar
    @ViewBuilder var detail: () -> Detail

    var body: some View {
        switch sizing {
        case .fixed(let width):
            HStack(spacing: 0) {
                sidebar().frame(width: width).clipped()
                Rectangle().fill(Signal.line).frame(width: 1)
                detailPane
            }
        case .resizable(let minimum, let ideal, let maximum):
            HSplitView {
                sidebar()
                    .frame(minWidth: minimum, idealWidth: ideal, maxWidth: maximum)
                    .clipped()
                detailPane
            }
        }
    }

    private var detailPane: some View {
        ScreensPane(minimumWidth: detailMinimumWidth, content: detail)
            .layoutPriority(1)
    }
}

private struct ScreensContentAreaKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var screensContentAreaApplied: Bool {
        get { self[ScreensContentAreaKey.self] }
        set { self[ScreensContentAreaKey.self] = newValue }
    }
}

struct ScreensContentAreaModifier: ViewModifier {
    @Environment(\.screensContentAreaApplied) private var applied

    func body(content: Content) -> some View {
        content
            .padding(applied ? 0 : 1)
            .environment(\.screensContentAreaApplied, true)
    }
}

extension View {
    /// Window scenes and design sheets share appearance without changing their content layout.
    func screensWindowRoot() -> some View {
        self
            .screensContentArea()
            .background(Signal.bg)
            .font(Signal.body)
            .foregroundStyle(Signal.ink)
            .tint(Signal.accent)
            .preferredColorScheme(.dark)
    }
}
