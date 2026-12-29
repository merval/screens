import AVFoundation
import CryptoKit
import Foundation
import ImageIO

extension PlanningCenter {
    struct VisualImport {
        var files: [String: MediaRef] = [:]
        var notes: [String] = []
        var selectedID: String?
        var selectionFailed = false
        var listingFailed = false
        var candidateIDs = Set<String>()

        // An explicit selection must never silently fall back to a different file.
        var cue: MediaRef? {
            if selectionFailed { return nil }
            if let selectedID { return files[selectedID] }
            return !listingFailed && candidateIDs.count == 1 ? files.values.first : nil
        }
    }

    /// Reuse the image importer's fitted slide layout and the already cached files.
    /// Scope identity to this organization, plan and item, so reimport never replaces an unrelated local deck.
    static func imageSlidePresentation(title: String, visuals: VisualImport, scope: String, itemPath: String) -> Presentation? {
        let images = visuals.files.values.filter { $0.kind == .image }.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.path < $1.path : order == .orderedAscending
        }
        guard !images.isEmpty else { return nil }
        let identity = "planningcenter-item-images:" + scope + ":" + itemPath
        var presentation = ImageImport.deck(title.isEmpty ? "Images" : title, images.map(\.url))
        presentation.id = MediaLibrary.stableID(identity)
        presentation.groups[0].id = MediaLibrary.stableID(identity + ":group")
        for (index, image) in images.enumerated() {
            let key = identity + ":" + image.id.uuidString
            presentation.groups[0].slides[index].id = MediaLibrary.stableID(key + ":slide")
            presentation.groups[0].slides[index].elements[0].id = MediaLibrary.stableID(key + ":element")
            presentation.groups[0].slides[index].elements[0].media = image
        }
        return presentation
    }

    static let visualAttachmentLimit: Int64 = 2 * 1024 * 1024 * 1024

    // Attachment discovery and the open action use only the published Services API:
    // https://api.planningcenteronline.com/docs/apps/services/versions/2018-11-01/vertices/attachment
    // https://api.planningcenteronline.com/docs/apps/services/versions/2018-11-01/vertices/item
    static func importVisuals(itemPath: String, paths: [String], chooseCue: Bool,
                              directory: URL, scope: String,
                              api: (String, String) async throws -> [String: Any],
                              download: (URL, URL) async throws -> Void = downloadVisualAttachment,
                              validate: (URL, MediaKind) async throws -> Void = validateVisualAttachment,
                              progress: (String) -> Void = { _ in }) async throws -> VisualImport {
        var result = VisualImport()
        var candidates: [(row: [String: Any], path: String)] = []
        if chooseCue {
            do {
                let response = try await api(itemPath + "/selected_attachment", "GET")
                if let row = response["data"] as? [String: Any] {
                    result.selectedID = row["id"] as? String
                    result.selectionFailed = result.selectedID == nil
                    candidates.append((row, itemPath + "/attachments"))
                }
            } catch is CancellationError { throw CancellationError() }
            catch let error as Problem where error.statusCode == 404 { }
            catch {
                try Task.checkCancellation()
                result.selectionFailed = true
                result.notes.append("Could not read selected attachment: \(error.localizedDescription)")
            }
        }
        for path in paths {
            var next: String? = path + "?per_page=100"
            var visited = Set<String>()
            while let page = next, visited.insert(page).inserted {
                try Task.checkCancellation()
                do {
                    let response = try await api(page, "GET")
                    candidates += (response["data"] as? [[String: Any]] ?? []).map { ($0, path) }
                    next = (response["links"] as? [String: Any])?["next"] as? String
                } catch is CancellationError { throw CancellationError() }
                catch {
                    try Task.checkCancellation()
                    result.listingFailed = true
                    result.notes.append("Could not read image/video attachments: \(error.localizedDescription)")
                    break
                }
            }
        }

        var seen = Set<String>()
        for (row, path) in candidates {
            try Task.checkCancellation()
            guard let id = row["id"] as? String, seen.insert(id).inserted else { continue }
            let a = row["attributes"] as? [String: Any] ?? [:]
            let originalName = a["filename"] as? String ?? a["display_name"] as? String ?? ""
            let name = (originalName.replacingOccurrences(of: "\\", with: "/") as NSString).lastPathComponent
                .replacingOccurrences(of: ":", with: "-")
            guard !name.isEmpty, name != ".", name != "..",
                  let probe = MediaRef.from(url: URL(fileURLWithPath: name)),
                  probe.kind == .image || probe.kind == .video else { continue }
            result.candidateIDs.insert(id)
            guard a["downloadable"] as? Bool == true,
                  a["deleted_at"] == nil || a["deleted_at"] is NSNull else {
                result.notes.append("Skipped \(name): download unavailable.")
                continue
            }
            // Revisions have separate paths, so updated files cannot overwrite a cue already in use.
            // Scope includes the API origin and organization ID, never a token or a signed file URL.
            let revision = [id, a["updated_at"] as? String ?? "", originalName,
                            String((a["file_size"] as? NSNumber)?.int64Value ?? 0)].joined(separator: "\n")
            let folder = directory.appendingPathComponent("Planning Center")
                .appendingPathComponent(visualDigest(scope)).appendingPathComponent(visualDigest(revision))
            let destination = folder.appendingPathComponent(name)
            let partial = folder.appendingPathComponent(".download-\(UUID().uuidString).\((name as NSString).pathExtension)")
            defer { try? FileManager.default.removeItem(at: partial) }
            do {
                guard (a["file_size"] as? NSNumber)?.int64Value ?? 0 <= visualAttachmentLimit else {
                    throw Problem(message: "File exceeds the 2 GB media limit.")
                }
                var reused = false
                if FileManager.default.fileExists(atPath: destination.path) {
                    do {
                        try await validate(destination, probe.kind)
                        reused = true
                    } catch is CancellationError { throw CancellationError() }
                    catch {
                        try Task.checkCancellation()
                        try FileManager.default.removeItem(at: destination)
                    }
                }
                if reused {
                    result.notes.append("Reused \(name)")
                } else {
                    progress("Downloading \(name)…")
                    let selfPath = (row["links"] as? [String: Any])?["self"] as? String ?? path + "/" + id
                    let response = try await api(selfPath + "/open", "POST")
                    let attributes = (response["data"] as? [String: Any])?["attributes"] as? [String: Any]
                    guard let address = attributes?["attachment_url"] as? String,
                          let url = URL(string: address), url.scheme == "https", url.host != nil,
                          url.user == nil, url.password == nil else {
                        throw Problem(message: "Planning Center did not provide a secure download link.")
                    }
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try await download(url, partial)
                    try Task.checkCancellation()
                    let size = try partial.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                    guard size > 0, Int64(size) <= visualAttachmentLimit else {
                        throw Problem(message: "Empty file or file exceeds the 2 GB media limit.")
                    }
                    try await validate(partial, probe.kind)
                    try FileManager.default.moveItem(at: partial, to: destination)
                    result.notes.append("Downloaded \(name)")
                }
                var media = probe
                media.path = destination.path
                media.id = MediaLibrary.stableID(destination.path)
                media.loop = false
                result.files[id] = media
            } catch is CancellationError { throw CancellationError() }
            catch {
                try Task.checkCancellation()
                result.notes.append("Skipped \(name): \(error.localizedDescription)")
            }
        }
        return result
    }

    private static func visualDigest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func validateVisualAttachment(_ url: URL, kind: MediaKind) async throws {
        if kind == .image {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                 kCGImageSourceThumbnailMaxPixelSize: 32] as CFDictionary) != nil else {
                throw Problem(message: "Not a readable image.")
            }
        } else {
            let asset = AVURLAsset(url: url)
            guard try await asset.load(.isPlayable), !(try await asset.loadTracks(withMediaType: .video)).isEmpty else {
                throw Problem(message: "Not a playable video on this Mac.")
            }
        }
    }

    static func downloadVisualAttachment(_ url: URL, to destination: URL) async throws {
        guard url.scheme == "https", url.host != nil, url.user == nil, url.password == nil else {
            throw Problem(message: "Media download requires a secure link.")
        }
        // An isolated session keeps API credentials and cookies off signed file requests.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 30 * 60
        let session = URLSession(configuration: configuration, delegate: PlanningCenterMediaTransfer(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (temporary, response) = try await session.download(from: url)
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw Problem(message: "Media download failed.")
        }
        let size = try temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, Int64(size) <= visualAttachmentLimit else {
            throw Problem(message: "Empty file or file exceeds the 2 GB media limit.")
        }
        try FileManager.default.moveItem(at: temporary, to: destination)
    }
}

private final class PlanningCenterMediaTransfer: NSObject, URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let url = request.url, url.scheme == "https", url.host != nil,
              url.user == nil, url.password == nil else { completionHandler(nil); return }
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > 2 * 1024 * 1024 * 1024 || totalBytesExpectedToWrite > 2 * 1024 * 1024 * 1024 {
            downloadTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) { }
}
