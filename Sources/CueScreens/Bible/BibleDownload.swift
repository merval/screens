import Foundation
import FreeUseBibleAPI

// Complete simplified translations: https://bible.helloao.org/docs/sdks/swift/
enum BibleDownload {
    static func catalog() async throws -> [ApiTranslation] {
        let response = try await FreeUseBibleAPI().getAvailableTranslations()
        return response.translations.filter { $0.license?.publicDomain == true }
            .sorted { $0.englishName < $1.englishName }
    }

    static func install(_ id: String, in root: URL) async throws -> Bible {
        let response = try await FreeUseBibleAPI().getSimpleCompleteTranslation(translation: id)
        let translation = response.translation
        guard translation.id == id, translation.license?.publicDomain == true,
              response.books.count == translation.numberOfBooks else {
            throw Bible.Problem(message: "Could not verify the complete public-domain edition of \(id).")
        }
        let books: [[String: Any]] = try response.books.map { book in
            try Task.checkCancellation()
            guard book.chapters.count == book.numberOfChapters else {
                throw Bible.Problem(message: "Incomplete book: \(book.name).")
            }
            let chapters = try book.chapters.enumerated().map { index, entry in
                guard entry.chapter.number == index + 1 else {
                    throw Bible.Problem(message: "Unexpected chapter numbering in \(book.name).")
                }
                return try numberedText(entry.chapter.content.compactMap { item in
                    guard case .verse(let verse) = item else { return nil }
                    return (verse.number, verse.text)
                })
            }
            return ["name": book.name, "chapters": chapters]
        }
        let file: [String: Any] = ["translation": translation.name, "abbreviation": id,
                                   "source": "https://bible.helloao.org/api/\(id)/complete.simple.json",
                                   "publicDomain": true, "books": books]
        let data = try JSONSerialization.data(withJSONObject: file)
        try Task.checkCancellation()
        return try BibleImport.install(data, in: root)
    }

    static func numberedText(_ verses: [(Int, String)]) throws -> [String?] {
        var result: [String?] = []
        for (number, text) in verses {
            guard number > result.count, number <= 10000 else {
                throw Bible.Problem(message: "Unsupported verse numbering at verse \(number).")
            }
            while result.count < number - 1 { result.append(nil) }
            result.append(text)
        }
        return result
    }
}
