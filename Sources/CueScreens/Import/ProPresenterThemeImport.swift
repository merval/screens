import Foundation

/// Derived from the maintainer's own Themes.protheme export, supplied for import development.
/// Repeated field 3 layouts contain base slides in field 1 and optional names in field 2.
/// User files are data; imported objects cannot execute source commands or integrations.
enum ProPresenterThemeImport {
    final class Extraction {
        let url: URL
        init(_ url: URL) { self.url = url }
        deinit { try? FileManager.default.removeItem(at: url) }
    }
    struct Report {
        var themes: [Theme] = []
        var notes: [String] = []
        var assets: [String: URL] = [:]
        var missingAssets: [String] = []
        /// Keep extracted media alive through review, then remove it on cancel/save.
        var extraction: Extraction? = nil
    }

    static func read(_ url: URL) throws -> Report {
        let fm = FileManager.default
        var directory: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &directory) else { throw ImportError.unreadable(url.lastPathComponent) }
        if directory.boolValue { return try folder(url) }
        if url.lastPathComponent == "Theme" {
            var report = try decode(Data(contentsOf: url), name: url.deletingLastPathComponent().lastPathComponent)
            resolveAssets(&report, in: url.deletingLastPathComponent())
            return report
        }
        guard url.pathExtension.lowercased() == "protheme" else { throw ImportError.unsupported(url.lastPathComponent) }
        let extraction = Extraction(try ImageImport.unzip(url))
        var report = try folder(extraction.url, rootName: url.deletingPathExtension().lastPathComponent)
        report.extraction = extraction
        return report
    }

    static func folder(_ root: URL, rootName: String? = nil) throws -> Report {
        let fm = FileManager.default
        let base = root.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        guard let iterator = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
                                          options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
            throw ImportError.unreadable(root.lastPathComponent)
        }
        var files: [URL] = []
        for case let file as URL in iterator where file.lastPathComponent == "Theme" {
            let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true,
                  file.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(base) else { continue }
            files.append(file)
        }
        guard !files.isEmpty else { throw ImportError.unreadable("a Theme file in \(root.lastPathComponent)") }
        var report = Report()
        for file in files.sorted(by: { $0.path.localizedStandardCompare($1.path) == .orderedAscending }) {
            let parent = file.deletingLastPathComponent()
            let name = parent.standardizedFileURL == root.standardizedFileURL ? (rootName ?? parent.lastPathComponent) : parent.lastPathComponent
            do {
                let result = try decode(Data(contentsOf: file), name: name)
                report.themes += result.themes; report.notes += result.notes
            } catch { report.notes.append("\(name): \(error.localizedDescription)") }
        }
        guard !report.themes.isEmpty else { throw ImportError.unreadable("any supported theme layouts in \(root.lastPathComponent)") }
        report.notes = Array(Set(report.notes)).sorted()
        resolveAssets(&report, in: root)
        return report
    }

    static func decode(_ data: Data, name: String) throws -> Report {
        guard data.count <= 16 * 1024 * 1024 else { throw ImportError.unreadable(name) }
        let root = PBMessage(data)
        guard root.complete, !root.messages(3).isEmpty else { throw ImportError.unreadable(name) }
        let layouts = root.messages(3)
        var report = Report()
        for (index, layout) in layouts.enumerated() {
            let label = layout.string(2)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = layouts.count == 1 ? name : "\(name) / \(label.flatMap { $0.isEmpty ? nil : $0 } ?? "Layout \(index + 1)")"
            guard layout.complete, let base = layout.message(1), base.complete,
                  let sw = base.message(6)?.double(1), let sh = base.message(6)?.double(2),
                  sw.isFinite, sh.isFinite, sw > 0.01, sh > 0.01 else {
                report.notes.append("\(title): skipped an invalid slide size or layout."); continue
            }
            var notes: [String] = []
            let elements = base.messages(1).compactMap { ProPresenterThemeGraphics.element($0, sx: canvasSize.width / sw, sy: canvasSize.height / sh, notes: &notes) }
            let texts = elements.filter { $0.kind == .text && $0.graphic?.textSource == nil && !$0.text.hasPrefix("{timer:") }
            let primary = texts.max { $0.box.w * $0.box.h < $1.box.w * $1.box.h }
            var theme = Theme(name: title, text: primary?.style ?? TextStyle(), textBox: primary?.box ?? .safe,
                              background: base.message(5).flatMap(ProPresenterThemeGraphics.color) ?? .clear)
            // Primary text receives box one; other text boxes keep their drawing order.
            let orderedSlots = primary.map { first in [first.id] + texts.filter { $0.id != first.id }.map(\.id) } ?? []
            theme.layout = ThemeLayout(elements: elements, textSlots: orderedSlots, sourceData: layout.sourceData)
            if elements.count != base.messages(1).count { notes.append("An invalid object could not be drawn; its source remains in the original layout.") }
            report.themes.append(theme)
            report.notes += notes.map { "\(title): \($0)" }
        }
        if report.themes.contains(where: { $0.layout?.elements.contains(where: { $0.graphic?.animation != nil }) == true }) {
            report.notes.append("Imported object builds use slide-start timing. Original trigger settings are retained in source data for future compatibility.")
        }
        return report
    }

    /// Resolve only within folders explicitly selected by the user. Absolute source
    /// paths never authorize reading another application's workspace or private data.
    static func resolveAssets(_ report: inout Report, in root: URL) {
        let fm = FileManager.default
        let base = root.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        guard let iterator = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles]) else { return }
        var files: [String: URL] = [:], byName: [String: [URL]] = [:]
        for case let url as URL in iterator {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  values.isRegularFile == true, values.isSymbolicLink != true else { continue }
            let path = url.resolvingSymlinksInPath().standardizedFileURL.path
            guard path.hasPrefix(base) else { continue }
            files[String(path.dropFirst(base.count))] = url
            byName[url.lastPathComponent, default: []].append(url)
        }
        var referenced = Set<String>()
        for var theme in report.themes { theme.mapPaths { path in if path.hasPrefix("theme-asset://") { referenced.insert(path) }; return path } }
        for key in referenced where report.assets[key] == nil {
            let relative = String(key.dropFirst("theme-asset://".count))
            if let exact = files[relative] { report.assets[key] = exact }
            else if let matches = byName[(relative as NSString).lastPathComponent], matches.count == 1 { report.assets[key] = matches[0] }
        }
        // Lottie may reference raster assets alongside its JSON; keep that hierarchy.
        for (key, url) in report.assets where url.pathExtension.lowercased() == "json" {
            guard let data = try? Data(contentsOf: url), data.count < 16 * 1024 * 1024,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let assets = json["assets"] as? [[String: Any]] else { continue }
            let parent = (String(key.dropFirst("theme-asset://".count)) as NSString).deletingLastPathComponent
            for asset in assets {
                guard let file = asset["p"] as? String, !file.hasPrefix("data:"),
                      let childKey = ProPresenterThemeGraphics.assetKey(parent + "/" + (asset["u"] as? String ?? "") + file) else { continue }
                referenced.insert(childKey)
                let path = String(childKey.dropFirst("theme-asset://".count))
                if let found = files[path] { report.assets[childKey] = found }
                else if let matches = byName[(path as NSString).lastPathComponent], matches.count == 1 { report.assets[childKey] = matches[0] }
            }
        }
        report.missingAssets = referenced.filter { report.assets[$0] == nil }.sorted()
    }

    /// Copy every supplied asset before committing library changes. A failure rolls
    /// back the new directory, and canceling review never creates library files.
    static func install(_ report: Report, in media: URL, existing: [Theme]) throws -> [Theme] {
        let fm = FileManager.default
        let folder = media.appendingPathComponent("Theme Imports/\(UUID().uuidString)")
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            var paths: [String: String] = [:]
            for (key, source) in report.assets {
                let relative = String(key.dropFirst("theme-asset://".count))
                guard ProPresenterThemeGraphics.assetKey(relative) == key else { throw ImportError.unreadable("an asset path") }
                let destination = folder.appendingPathComponent(relative)
                try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: source, to: destination)
                paths[key] = destination.path
            }
            var themes = prepared(report.themes, existing: existing)
            for i in themes.indices {
                var copyError: Error?
                themes[i].mapPaths { path in
                    guard path.hasPrefix("theme-asset://") else { return path }
                    if let mapped = paths[path] { return mapped }
                    let relative = String(path.dropFirst("theme-asset://".count))
                    guard ProPresenterThemeGraphics.assetKey(relative) == path else { return path }
                    let destination = folder.appendingPathComponent(relative)
                    if let source = report.assets[path] {
                        do {
                            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                            try fm.copyItem(at: source, to: destination)
                        } catch { copyError = error }
                    }
                    paths[path] = destination.path
                    return destination.path
                }
                if let copyError { throw copyError }
            }
            return themes
        } catch { try? fm.removeItem(at: folder); throw error }
    }

    static func prepared(_ themes: [Theme], existing: [Theme]) -> [Theme] {
        var names = Set(existing.map(\.name))
        return themes.map { original in
            var theme = original; theme.id = UUID()
            var suffix = 2
            while names.contains(theme.name) { theme.name = "\(original.name) (\(suffix))"; suffix += 1 }
            names.insert(theme.name)
            return theme
        }
    }
}
