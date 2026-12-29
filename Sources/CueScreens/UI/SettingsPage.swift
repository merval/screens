import SwiftUI

/// Page-level rules live here; individual sections and control rows supply their own content.
enum SettingsPageLayout {
    static let inset: CGFloat = 32
    static let maximumWidth: CGFloat = 980
    static let headerGap: CGFloat = 28
    static let sectionGap: CGFloat = 24
}

/// A fixed header above either a scrolling column of sections or an existing form/editor.
/// Use contained content only when it already owns its scrolling, to avoid nested scroll views.
struct SettingsPage<Actions: View, Content: View>: View {
    enum Layout { case scrolling, contained }

    var page: SettingsView.Page
    var layout: Layout = .scrolling
    @ViewBuilder var actions: () -> Actions
    @ViewBuilder var content: () -> Content
    @Environment(\.settingsPageHosted) private var hosted

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The outer page owns the header; nested pages retain their content layout.
            if !hosted {
                SettingsPageHeader(page: page, actions: actions)
                    .padding(.horizontal, SettingsPageLayout.inset)
                    .frame(maxWidth: SettingsPageLayout.maximumWidth, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, SettingsPageLayout.inset)
                    .padding(.bottom, SettingsPageLayout.headerGap)
            }

            switch layout {
            case .scrolling:
                ScrollView {
                    VStack(alignment: .leading, spacing: SettingsPageLayout.sectionGap) {
                        content()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, SettingsPageLayout.inset)
                    .padding(.bottom, SettingsPageLayout.inset)
                    .frame(maxWidth: SettingsPageLayout.maximumWidth, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            case .contained:
                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Signal.bg)
        .font(Signal.body)
        .foregroundStyle(Signal.ink)
        .tint(Signal.accent)
        .environment(\.settingsPageHosted, true)
        .clipped()
    }
}

extension SettingsPage where Actions == EmptyView {
    init(page: SettingsView.Page, layout: Layout = .scrolling, @ViewBuilder content: @escaping () -> Content) {
        self.init(page: page, layout: layout, actions: { EmptyView() }, content: content)
    }
}

private struct SettingsPageHostedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Settings owns the page header; reusable page content must not draw another one.
    var settingsPageHosted: Bool {
        get { self[SettingsPageHostedKey.self] }
        set { self[SettingsPageHostedKey.self] = newValue }
    }
}

struct SettingsPageHeader<Actions: View>: View {
    var page: SettingsView.Page
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Caps(SettingsView.Page.system.contains(page) ? "System" : "Show", color: Signal.accent)
                Text(page.title.uppercased()).font(Signal.title).tracking(-0.28)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 16)
            actions()
        }
        .foregroundStyle(Signal.ink)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings-page-header")
    }
}

extension SettingsPageHeader where Actions == EmptyView {
    init(page: SettingsView.Page) { self.init(page: page, actions: { EmptyView() }) }
}

#if DEBUG
#Preview("Base Settings page") {
    ScreensPreview {
        SettingsPage(page: .general) {
            SettingsCard(title: "Section title", subtitle: "A description of the settings in this section.") {
                Toggle("Example setting", isOn: .constant(true))
            }
            SettingsCard(title: "Another section") {
                Text("Page content uses the shared width, margins and section spacing.")
            }
        }
    }
    .frame(width: 900, height: 640)
}
#endif
