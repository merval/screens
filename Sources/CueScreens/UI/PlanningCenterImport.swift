import SwiftUI

struct PlanningCenterImport: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("planningcenter.attachPads") private var attachPads = false
    @State private var types: [PlanningCenter.ServiceType] = []
    @State private var plans: [PlanningCenter.Plan] = []
    @State private var typeID = ""
    @State private var planID = ""
    @State private var busy = false
    @State private var errorMessage: String?
    @State private var result: PlanningCenter.Result?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Import from Planning Center").font(Signal.heading)
            if let result {
                Text(result.playlist).font(.headline)
                ScrollView { Text(result.lines.joined(separator: "\n")).frame(maxWidth: .infinity, alignment: .leading) }
            } else {
                if !PlanningCenter.signedIn {
                    Form { PlanningCenterSettings() }
                        .frame(height: 240)
                }
                HStack {
                    Button("Load services") { load() }.disabled(busy)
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
                Text("Imports the service order, matches songs in your library, and brings in available lyrics, attached SongSelect text exports, and arrangements. Importing the same plan again updates its existing service.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if let errorMessage { Text(errorMessage).foregroundStyle(Signal.warning) }
            HStack {
                Button(result == nil ? "Cancel" : "Done") { dismiss() }.disabled(busy)
                Spacer()
                if result == nil {
                    Button("Import plan") {
                        guard UIState.shared.allows(.editPlaylist), UIState.shared.allows(.editLibrary) else { return }
                        busy = true
                        errorMessage = nil
                        Task { @MainActor in
                            defer { busy = false }
                            do { result = try await PlanningCenter.importPlan(serviceType: typeID, plan: planID, attachPads: attachPads) }
                            catch { errorMessage = error.localizedDescription }
                        }
                    }.disabled(busy || planID.isEmpty)
                }
            }
        }
        .padding(20).frame(width: 560, height: PlanningCenter.signedIn ? 530 : 680)
        .interactiveDismissDisabled(busy)
        .task { if PlanningCenter.signedIn { load() } }
        .task(id: typeID) {
            plans = []
            planID = ""
            guard !typeID.isEmpty else { return }
            busy = true
            defer { busy = false }
            do {
                let loaded = try await PlanningCenter.plans(typeID)
                try Task.checkCancellation()
                plans = loaded
                planID = loaded.first?.id ?? ""
                if loaded.isEmpty { errorMessage = "No upcoming plans for this service type." }
            } catch is CancellationError { }
            catch { errorMessage = error.localizedDescription }
        }
    }

    private func load() {
        busy = true
        errorMessage = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                types = try await PlanningCenter.serviceTypes()
                typeID = ""
                if types.isEmpty { errorMessage = "No service types are available to this account." }
            } catch { errorMessage = error.localizedDescription }
        }
    }
}
