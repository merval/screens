import SwiftUI

struct PlanningCenterImport: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("planningcenter.attachPads") private var attachPads = false
    @AppStorage("planningcenter.importMedia") private var importMedia = false
    @AppStorage("planningcenter.imagesAsSlides") private var imagesAsSlides = false
    @State private var types: [PlanningCenter.ServiceType] = []
    @State private var plans: [PlanningCenter.Plan] = []
    @State private var typeID = ""
    @State private var planID = ""
    @Binding private var busy: Bool
    @State private var credentialAccessRequired = false
    @State private var errorMessage: String?
    @State private var result: PlanningCenter.Result?
    @State private var importTask: Task<Void, Never>?
    @State private var progress = ""
    @State private var songLibrary = false

    init(working: Binding<Bool>) {
        _busy = working
    }

    #if DEBUG
    enum PreviewState {
        case connected, notConnected, credentialsUnavailable
    }

    private var previewState: PreviewState = .connected

    /// Explicit fixtures keep Canvas states independent of this Mac's saved credentials.
    init(preview: PreviewState) {
        _busy = .constant(false)
        previewState = preview
        _credentialAccessRequired = State(initialValue: preview == .credentialsUnavailable)
        _errorMessage = State(initialValue: preview == .credentialsUnavailable
            ? PlanningCenter.credentialsUnavailableMessage : nil)
    }
    #endif

    private var isSignedIn: Bool {
        #if DEBUG
        if PreviewRuntime.isActive { return previewState != .notConnected }
        #endif
        return PlanningCenter.signedIn
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Import from Planning Center").font(Signal.heading)

            if !isSignedIn || credentialAccessRequired {
                if errorMessage == nil {
                    Text("Connect Planning Center in Settings to import a service.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                OpenSettingsButton(title: "Open Planning Center settings", page: .general, section: .planningCenter)
                    .disabled(PreviewRuntime.isActive)
            }
            Button("Browse song library…") { songLibrary = true }
                .disabled(busy || PreviewRuntime.isActive)
            if let result {
                Text(result.playlist).font(.headline)
                ScrollView {
                    Text(result.lines.joined(separator: "\n"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 240)
            } else {
                HStack {
                    Button("Load services") { load() }.disabled(busy || PreviewRuntime.isActive)
                    if busy { ProgressView().controlSize(.small) }
                }
                Picker("Service type", selection: $typeID) {
                    Text("Choose a service type").tag("")
                    ForEach(types, id: \.id) { Text($0.name).tag($0.id) }
                }.disabled(busy || types.isEmpty)
                Picker("Plan", selection: $planID) {
                    Text("Choose a plan").tag("")
                    ForEach(plans, id: \.id) { item in
                        Text(item.dates + (item.title.isEmpty ? "" : " · " + item.title)).tag(item.id)
                    }
                }.disabled(busy || plans.isEmpty)
                Toggle("Automatically attach pads by song key", isOn: $attachPads)
                    .disabled(busy)
                    .help("Matches audio filenames in your media library, such as Pad - D.mp3. Keeps existing audio and reports missing or ambiguous matches.")
                Toggle("Download attached images and videos", isOn: $importMedia)
                    .disabled(busy)
                    .help("Saves files in this library for offline use. A selected or sole attachment becomes a cue for a non-song entry. Other files stay in the media library. Videos play once. Maximum file size is 2 GB.")
                Toggle("Create a slide for each attached image", isOn: $imagesAsSlides)
                    .padding(.leading, 18)
                    .disabled(busy || !importMedia)
                    .help("Groups each non-song item's images into a presentation named after the item, in filename order. Requires image/video downloads. Videos stay in the media library when images become slides.")
                if !progress.isEmpty {
                    Text(progress).font(.callout).foregroundStyle(.secondary)
                }
                Text("Imports the service order, matches songs in your library, and brings in available lyrics, attached SongSelect text exports, and arrangements. Importing the same plan again updates its existing service.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if let errorMessage { Text(errorMessage).foregroundStyle(Signal.warning) }
            HStack {
                Button(result == nil ? "Cancel" : "Done") {
                    if let importTask { importTask.cancel() }
                    else { dismiss() }
                }.disabled(busy && importTask == nil)
                Spacer()
                if result == nil {
                    Button("Import plan") {
                        guard UIState.shared.allows(.editPlaylist), UIState.shared.allows(.editLibrary) else { return }
                        busy = true
                        errorMessage = nil
                        importTask = Task { @MainActor in
                            defer { busy = false; importTask = nil; progress = "" }
                            do {
                                result = try await PlanningCenter.importPlan(serviceType: typeID, plan: planID, attachPads: attachPads,
                                                                            importMedia: importMedia, imagesAsSlides: imagesAsSlides, progress: { progress = $0 })
                            }
                            catch is CancellationError { errorMessage = "Import cancelled. Completed downloads and presentations remain in the library." }
                            catch { show(error) }
                        }
                    }.disabled(busy || planID.isEmpty)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .interactiveDismissDisabled(busy)
        .screensSheet(isPresented: $songLibrary) { PlanningCenterSongsBrowser() }
        .task { if !PreviewRuntime.isActive && isSignedIn { load() } }
        .task(id: typeID) {
            plans = []
            planID = ""
            guard !PreviewRuntime.isActive, !typeID.isEmpty else { return }
            busy = true
            defer { busy = false }
            do {
                let loaded = try await PlanningCenter.plans(typeID)
                try Task.checkCancellation()
                plans = loaded
                planID = loaded.first?.id ?? ""
                if loaded.isEmpty { errorMessage = "No upcoming plans for this service type." }
            } catch is CancellationError { }
            catch { show(error) }
        }
    }

    private func show(_ error: Error) {
        errorMessage = error.localizedDescription
        credentialAccessRequired = (error as? PlanningCenter.Problem)?.requiresCredentialAccess == true
    }

    private func load() {
        busy = true
        errorMessage = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                types = try await PlanningCenter.serviceTypes()
                credentialAccessRequired = false
                typeID = ""
                if types.isEmpty { errorMessage = "No service types are available to this account." }
            } catch { show(error) }
        }
    }
}

#if DEBUG
#Preview("Connected") {
    ScreensPreview { PlanningCenterImport(preview: .connected) }
}

#Preview("Not connected") {
    ScreensPreview { PlanningCenterImport(preview: .notConnected) }
}

#Preview("Credentials unavailable") {
    ScreensPreview { PlanningCenterImport(preview: .credentialsUnavailable) }
}
#endif
