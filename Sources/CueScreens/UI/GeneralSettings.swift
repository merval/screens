import SwiftUI
import AppKit

struct GeneralSettings: View {
    var store = Store.shared
    @AppStorage("settingsGeneralSection") private var requestedSection = ""
    @State private var highlight = SettingsSectionHighlight()
    var body: some View {
        ScrollViewReader { proxy in
            SettingsPage(page: .general) {
                SettingsCard(title: "Service times") { ServiceTimesEditor() }
                SettingsCard(title: "Transitions") {
                    ShowTransitions()
                }
                SettingsCard(title: "Logo") {
                    HStack {
                        Text(store.show.logo?.name ?? "No logo selected")
                            .foregroundStyle(Signal.inkMuted)
                        Spacer()
                        Button("Choose…") {
                            if let path = pickFile(), let media = MediaRef.from(url: URL(fileURLWithPath: path)) {
                                store.editShow { $0.logo = media }
                            }
                        }
                        if store.show.logo != nil { Button("Remove") { store.editShow { $0.logo = nil } } }
                    }
                }
                SettingsCard(title: "Library") {
                    LabeledContent("Folder") {
                        Button(store.root.path) { NSWorkspace.shared.activateFileViewerSelecting([store.root]) }
                            .buttonStyle(.link)
                            .lineLimit(1).truncationMode(.middle)
                            .help(store.root.path)
                    }
                    Text("Backups and missing media: Library and Backups.")
                        .font(Signal.bodySm).foregroundStyle(Signal.inkMuted)
                }
                SettingsCard(title: "Planning Center", highlighted: highlight.request?.section == .planningCenter) {
                    PlanningCenterSettings()
                }
                .id(SettingsView.GeneralSection.planningCenter.rawValue)
                SettingsCard(title: "PraiseCharts") { PraiseChartsSettings() }
                SettingsCard(title: "About") {
                    Text(Notices.text).font(Signal.sans(11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    // The license and notices travel inside the app (Apache 2.0, section 4).
                    HStack(spacing: 16) {
                        ForEach(["LICENSE", "NOTICE"], id: \.self) { f in
                            if let url = Bundle.main.url(forResource: f, withExtension: "txt") {
                                Button(f == "LICENSE" ? "License (Apache 2.0)" : "Notices") { NSWorkspace.shared.open(url) }.buttonStyle(.link)
                            }
                        }
                    }
                }
                SettingsCard(title: "Keyboard shortcuts") {
                    Text("Right, down or space: next slide. Left or up: previous. F1 clear all, F2 slide, F3 media, F4 overlays, F5 messages, F6 logo. C, V, B, P, T, E, I jump to Chorus, Verse, Bridge, Pre-Chorus, Tag, Ending, Intro. Command up and down change playlist item. Command 1 shows or hides screens.")
                        .foregroundStyle(.secondary)
                }
            }
            .task(id: requestedSection) {
                guard let request = SettingsSectionRequest(rawValue: requestedSection) else { return }
                await Task.yield()
                guard !Task.isCancelled else { return }
                proxy.scrollTo(request.section.rawValue, anchor: .top)
                highlight.show(request)
                requestedSection = ""
            }
            .task(id: highlight.request?.id) {
                guard let id = highlight.request?.id else { return }
                do { try await Task.sleep(for: .seconds(4)) }
                catch { return }
                highlight.clear(ifMatching: id)
            }
            .onDisappear { highlight.clear() }
        }
    }
}

#if DEBUG
#Preview("General Settings") {
    ScreensPreview { GeneralSettings() }
        .frame(width: 900, height: 720)
}
#endif
