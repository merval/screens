import Foundation

/// Only the bundled contract supplies rules. A translation's $schema is editor metadata.
enum BibleImport {
    private typealias Rule = [String: Any]

    private static let schema: Result<Rule, Error> = Result {
        var url = Bundle.main.url(forResource: "Bible.schema", withExtension: "json")
        #if DEBUG
        if url == nil {
            url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Resources/Bible.schema.json")
        }
        #endif
        guard let url, let rule = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? Rule else {
            throw Bible.Problem(message: "The Bible schema is unavailable.")
        }
        return rule
    }

    // Evaluate the subset used by Bible.schema.json. Fail closed if the contract changes.
    private static func validate(_ value: Any, rule: Rule, path: String) throws {
        let supported = ["$schema", "title", "description", "definitions", "$ref", "type",
                         "properties", "required", "additionalProperties", "items", "minItems", "pattern"]
        let unsupported = Bible.Problem(message: "Unsupported Bible schema at \(path).")
        guard rule.keys.allSatisfy(supported.contains) else { throw unsupported }
        if let ref = rule["$ref"] as? String {
            guard ref == "#/definitions/text",
                  let definitions = try schema.get()["definitions"] as? Rule,
                  let text = definitions["text"] as? Rule else { throw unsupported }
            try validate(value, rule: text, path: path)
            return
        }
        func invalid(_ reason: String) -> Bible.Problem { Bible.Problem(message: "\(path): \(reason)") }
        let type = rule["type"] as? String
        // Draft 7 applies the pattern only to strings in nullable verse slots.
        let nullableText = rule["type"] as? [String] == ["string", "null"]
        if nullableText && value is NSNull { return }
        switch nullableText ? "string" : type {
        case "object":
            guard let object = value as? Rule else { throw invalid("Expected an object.") }
            guard let properties = rule["properties"] as? [String: Rule],
                  let required = rule["required"] as? [String] else { throw unsupported }
            for key in required where object[key] == nil { throw invalid("Missing \(key).") }
            for (key, child) in object {
                if let property = properties[key] {
                    try validate(child, rule: property, path: "\(path).\(key)")
                } else if rule["additionalProperties"] as? Bool == false {
                    throw invalid("Unknown field \(key).")
                }
            }
        case "array":
            guard let array = value as? [Any] else { throw invalid("Expected an array.") }
            guard let items = rule["items"] as? Rule else { throw unsupported }
            guard array.count >= (rule["minItems"] as? Int ?? 0) else { throw invalid("Empty array.") }
            for (index, child) in array.enumerated() {
                try validate(child, rule: items, path: "\(path)[\(index)]")
            }
        case "string":
            guard let string = value as? String else { throw invalid("Expected text.") }
            if let pattern = rule["pattern"] as? String,
               string.range(of: pattern, options: .regularExpression) == nil {
                throw invalid("Expected nonblank text.")
            }
        case "boolean":
            guard CFGetTypeID(value as CFTypeRef) == CFBooleanGetTypeID() else {
                throw invalid("Expected true or false.")
            }
        default: throw unsupported
        }
    }

    static func installed(in root: URL) throws -> [Bible] {
        let folder = root.appendingPathComponent("Bibles")
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        return try files.filter { $0.pathExtension == "json" }.map {
            Bible(file: try JSONDecoder().decode(Bible.File.self, from: Data(contentsOf: $0)))
        }.sorted { $0.translation < $1.translation }
    }

    static func install(_ data: Data, in root: URL) throws -> Bible {
        let object = try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
        try validate(object, rule: schema.get(), path: "$")
        let bible = Bible(file: try JSONDecoder().decode(Bible.File.self, from: data))
        let existing = [Bible.kjv] + (try installed(in: root))
        let code = bible.abbreviation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !existing.contains(where: {
            $0.abbreviation.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(code) == .orderedSame
        }) else { throw Bible.Problem(message: "A translation with abbreviation \(code) is already installed.") }

        let folder = root.appendingPathComponent("Bibles")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appendingPathComponent(UUID().uuidString + ".json"), options: .atomic)
        return bible
    }
}
