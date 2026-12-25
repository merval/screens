import Foundation

extension PlanningCenter {
    struct AttachmentResult {
        var presentation: Presentation?
        var notes: [String] = []
    }

    // Official attachment listing and open action:
    // https://api.planningcenteronline.com/docs/apps/services/versions/2018-11-01/vertices/attachment
    // Files come only from the connected church's library; no SongSelect account is contacted.
    static func attachedSong(paths: [String],
                             api: (String, String) async throws -> [String: Any],
                             download: (URL) async throws -> Data) async -> AttachmentResult {
        var result = AttachmentResult()
        var seen = Set<String>()
        for path in paths {
            var next: String? = path + "?per_page=100"
            var pages = Set<String>()
            while let page = next, pages.insert(page).inserted {
                do {
                    let response = try await api(page, "GET")
                    next = (response["links"] as? [String: Any])?["next"] as? String
                    for row in response["data"] as? [[String: Any]] ?? [] {
                        guard let id = row["id"] as? String, seen.insert(id).inserted else { continue }
                        let a = row["attributes"] as? [String: Any] ?? [:]
                        let name = a["filename"] as? String ?? a["display_name"] as? String ?? ""
                        let ext = (name as NSString).pathExtension.lowercased()
                        guard ["txt", "text", "lyrics", "cho", "chordpro", "chopro", "crd"].contains(ext) else { continue }
                        guard (a["downloadable"] as? Bool) != false, a["deleted_at"] is NSNull || a["deleted_at"] == nil else { continue }
                        do {
                            if (a["file_size"] as? Int ?? 0) > attachmentLimit { throw Problem(message: "File exceeds the 2 MB text limit.") }
                            let data: Data
                            if let content = a["content"] as? String, !content.isEmpty {
                                data = Data(content.utf8)
                            } else {
                                let selfPath = (row["links"] as? [String: Any])?["self"] as? String ?? path + "/" + id
                                let opened = try await api(selfPath + "/open", "POST")
                                let activity = (opened["data"] as? [String: Any])?["attributes"] as? [String: Any] ?? [:]
                                guard let address = activity["attachment_url"] as? String, let url = URL(string: address) else {
                                    throw Problem(message: "Planning Center did not provide a download link.")
                                }
                                data = try await download(url)
                            }
                            result.presentation = try parseSongSelectAttachment(data, filename: name)
                            result.notes.append("attachment: \(name)")
                            return result
                        } catch {
                            result.notes.append("Skipped \(name): \(error.localizedDescription)")
                        }
                    }
                } catch {
                    result.notes.append("Could not read attachments: \(error.localizedDescription)")
                    break
                }
            }
        }
        return result
    }

    static let attachmentLimit = 2 * 1024 * 1024

    static func parseSongSelectAttachment(_ data: Data, filename: String) throws -> Presentation {
        guard data.count <= attachmentLimit else { throw Problem(message: "File exceeds the 2 MB text limit.") }
        let text = try TextImport.decodeText(data, name: filename)
        let title = (filename as NSString).deletingPathExtension
        let p: Presentation
        if TextImport.looksLikeChordPro(text) {
            p = TextImport.withChords(TextImport.chordPro(text, fallbackTitle: title), text)
        } else {
            p = TextImport.plain(text, title: title)
        }
        guard !p.ccli.songNumber.isEmpty, p.groups.contains(where: { !$0.slides.isEmpty }),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<") else {
            throw Problem(message: "Not a SongSelect text export with lyrics and a CCLI song number.")
        }
        return p
    }

    static func downloadAttachment(_ url: URL) async throws -> Data {
        guard url.scheme == "https", url.host != nil, url.user == nil, url.password == nil else {
            throw Problem(message: "Attachment download requires a secure link.")
        }
        // Signed file links do not receive the church's API credentials or cookies.
        let session = URLSession(configuration: .ephemeral, delegate: PlanningCenterRedirects(origin: nil), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw Problem(message: "Attachment download failed.")
        }
        guard response.expectedContentLength <= attachmentLimit else { throw Problem(message: "File exceeds the 2 MB text limit.") }
        var data = Data()
        for try await byte in bytes {
            guard data.count < attachmentLimit else { throw Problem(message: "File exceeds the 2 MB text limit.") }
            data.append(byte)
        }
        return data
    }
}

/// Authenticated API redirects stay on the API origin. Signed downloads may redirect only over HTTPS.
final class PlanningCenterRedirects: NSObject, URLSessionTaskDelegate {
    let origin: URL?
    init(origin: URL?) { self.origin = origin }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let url = request.url, url.user == nil, url.password == nil else { completionHandler(nil); return }
        if let origin {
            completionHandler(url.scheme == origin.scheme && url.host == origin.host && url.port == origin.port ? request : nil)
        } else {
            completionHandler(url.scheme == "https" ? request : nil)
        }
    }
}
