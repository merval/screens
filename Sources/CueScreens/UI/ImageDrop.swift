import SwiftUI
import UniformTypeIdentifiers

/// A Finder file keeps its name. A drag from a browser can carry only image data.
struct DroppedPicture: Transferable {
    var url: URL?
    var bytes: Data?

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(importing: { (url: URL) in DroppedPicture(url: url) })
        DataRepresentation(importedContentType: .image) { data in DroppedPicture(bytes: data) }
    }

    @MainActor func install() throws -> MediaRef {
        let access = url?.startAccessingSecurityScopedResource() == true
        defer { if access { url?.stopAccessingSecurityScopedResource() } }
        let data: Data
        if let url, url.isFileURL { data = try Data(contentsOf: url) }
        else if let bytes { data = bytes }
        else { throw CocoaError(.fileReadUnsupportedScheme) }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source), let ext = UTType(type as String)?.preferredFilenameExtension,
              CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 64
              ] as CFDictionary) != nil else { throw CocoaError(.fileReadCorruptFile) }
        let folder = Store.shared.mediaDir.appendingPathComponent("Dropped images")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = url?.deletingPathExtension().lastPathComponent ?? "Image"
        let file = folder.appendingPathComponent(String(name.prefix(32)) + "-" + UUID().uuidString).appendingPathExtension(ext)
        try data.write(to: file, options: .atomic)
        return MediaRef(path: file.path, kind: .image)
    }
}

extension View {
    /// Specific drop targets take precedence over the window's media-bin fallback.
    func acceptsPictures(_ hint: String, single: Bool = false, requires: ShowGate = .editLibrary,
                         receive: @escaping @MainActor ([MediaRef], CGPoint) -> Void) -> some View {
        modifier(PictureDrop(hint: hint, single: single, requires: requires, receive: receive))
    }
}

private struct PictureDrop: ViewModifier {
    let hint: String
    let single: Bool
    let requires: ShowGate
    let receive: @MainActor ([MediaRef], CGPoint) -> Void
    @State private var targeted = false
    @State private var failure: String?

    func body(content: Content) -> some View {
        content
            .overlay {
                if targeted {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(Signal.accent, lineWidth: 2)
                        .overlay(Text(hint).padding(8).background(Signal.surface, in: Capsule()))
                        .allowsHitTesting(false)
                }
            }
            .dropDestination(for: DroppedPicture.self) { pictures, point in
                guard !pictures.isEmpty, UIState.shared.allows(.editLibrary), UIState.shared.allows(requires) else { return false }
                if single && pictures.count != 1 { failure = "Choose one image for this logo."; return false }
                do {
                    var refs: [MediaRef] = []
                    do {
                        for picture in pictures { refs.append(try picture.install()) }
                    } catch {
                        for ref in refs { try? FileManager.default.removeItem(at: ref.url) }
                        throw error
                    }
                    let store = Store.shared
                    store.editShow { $0.media.append(contentsOf: refs) }
                    receive(refs, point)
                    return true
                } catch { failure = error.localizedDescription; return false }
            } isTargeted: { targeted = $0 }
            .alert("Image drop failed", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK") { failure = nil }
            } message: { Text(failure ?? "") }
    }
}
