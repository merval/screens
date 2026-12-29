import SwiftUI
import FreeUseBibleAPI

struct BibleDownloadSheet: View {
    let root: URL
    let installed: [String]
    let onInstall: (Bible) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var catalog: [ApiTranslation] = []
    @State private var query = ""
    @State private var downloading: String?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Public-domain translations").font(Signal.heading)
            Link("Free Use Bible API", destination: URL(string: "https://bible.helloao.org/")!)
            TextField("Search by translation, language or ID", text: $query)
            if let errorMessage {
                Text(errorMessage).foregroundStyle(Signal.warning)
            } else if catalog.isEmpty {
                ProgressView("Loading translations…")
            }
            List(catalog.filter { item in
                query.isEmpty || [item.name, item.englishName, item.language, item.id]
                    .contains { $0.localizedCaseInsensitiveContains(query) }
            }, id: \.id) { item in
                HStack {
                    VStack(alignment: .leading) {
                        Text(item.name)
                        Text("\(item.englishName) · \(item.language) · \(item.id)").foregroundStyle(.secondary)
                    }
                    Spacer()
                    if installed.contains(item.id.lowercased()) {
                        Text("Installed")
                    } else {
                        Button(downloading == item.id ? "Downloading…" : "Download") {
                            downloading = item.id
                            errorMessage = nil
                            Task {
                                defer { downloading = nil }
                                do {
                                    let bible = try await BibleDownload.install(item.id, in: root)
                                    onInstall(bible)
                                    dismiss()
                                } catch { errorMessage = error.localizedDescription }
                            }
                        }.disabled(downloading != nil)
                    }
                }
            }
            Button("Close") { dismiss() }.disabled(downloading != nil)
        }
        .padding(20).frame(width: 580, height: 460)
        .interactiveDismissDisabled(downloading != nil)
        .task {
            do { catalog = try await BibleDownload.catalog() }
            catch { errorMessage = error.localizedDescription }
        }
    }
}
