import AppKit
import SwiftUI

/// Import is an explicit library edit. Selecting a file only prepares a review;
/// it never changes presentation choices or library defaults.
struct ThemeImportButton: View {
    var didImport: ([Theme]) -> Void = { _ in }
    @State private var report: ProPresenterThemeImport.Report?
    @State private var error: String?
    private var canImport: Bool { UIState.shared.gate(.editLibrary) == .open && !Store.readOnly }

    var body: some View {
        Button("Import Themes…", action: choose).disabled(!canImport)
            .help("Import your ProPresenter .protheme export or a folder containing Theme files")
            .screensSheet(isPresented: Binding(get: { report != nil }, set: { if !$0 { report = nil } })) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Review imported themes").font(.title2)
                    Text("Each layout becomes a separate theme. Text boxes, artwork, media and effects stay together in each layout. Included media is copied into your library. Missing files remain available for relinking.")
                        .foregroundStyle(.secondary)
                    if let report {
                        Text("\(report.themes.count) layouts ready to import").font(.headline)
                        List {
                            Section("Themes") { ForEach(report.themes) { Text($0.name) } }
                            Section("Missing media (\(report.missingAssets.count))") {
                                ForEach(report.missingAssets, id: \.self) { Text(String($0.dropFirst("theme-asset://".count))) }
                            }
                            Section("Import notes") {
                                ForEach(Array(report.notes.enumerated()), id: \.offset) { _, note in Text(note) }
                            }
                        }
                    }
                    if let error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
                    HStack {
                        Button("Cancel") { report = nil }.keyboardShortcut(.cancelAction)
                        Button("Add Asset Folder…", action: addAssets)
                        Spacer()
                        Button("Import Themes", action: save)
                            .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                            .disabled(!canImport || report?.themes.isEmpty != false)
                    }
                }
                .padding(20).frame(width: 650, height: 560)
            }
            .alert("Theme import failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
    }

    private func choose() {
        guard canImport else { return }
        let panel = NSOpenPanel()
        panel.title = "Import ProPresenter Themes"
        panel.message = "Choose your .protheme export, a Theme file, or a folder containing Theme files."
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { report = try ProPresenterThemeImport.read(url) }
        catch { self.error = error.localizedDescription }
    }

    private func addAssets() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false; panel.canChooseDirectories = true
        panel.title = "Locate exported theme assets"
        guard panel.runModal() == .OK, let url = panel.url, var report else { return }
        ProPresenterThemeImport.resolveAssets(&report, in: url)
        self.report = report
    }

    private func save() {
        guard canImport, let report, !report.themes.isEmpty else { return }
        let store = Store.shared
        do {
            let themes = try ProPresenterThemeImport.install(report, in: store.mediaDir, existing: store.show.themes)
            store.performOperatorEdit { store.editShow { $0.themes.append(contentsOf: themes) } }
            self.report = nil
            didImport(themes)
        } catch { self.error = error.localizedDescription }
    }
}
