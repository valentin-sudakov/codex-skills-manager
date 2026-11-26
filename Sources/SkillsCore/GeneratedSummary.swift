import Foundation

public enum GenerationError: Error, LocalizedError {
    case invalidText, invalidCategory
    public var errorDescription: String? {
        switch self {
        case .invalidText: "Codex вернул пустое, слишком длинное или некорректное русское описание."
        case .invalidCategory: "Codex предложил категорию, которой нет в справочнике."
        }
    }
}

public struct GeneratedSummary: Decodable, Sendable {
    public let description: String
    public let categoryID: String
    public let subcategoryID: String?
    public let reason: String
    public var text: String { description.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var selection: CategorySelection { .init(categoryID: categoryID, subcategoryID: subcategoryID) }

    public static func parse(_ data: Data, catalog: CategoryCatalog) throws -> Self {
        let output = try JSONDecoder().decode(Self.self, from: data)
        let text = output.text
        let sentenceCount = text.filter { ".!?".contains($0) }.count
        guard !text.isEmpty, text.count <= 800, (1...5).contains(sentenceCount), text.range(of: "[А-Яа-яЁё]", options: .regularExpression) != nil else { throw GenerationError.invalidText }
        guard catalog.isValidSelection(categoryID: output.categoryID, subcategoryID: output.subcategoryID) else { throw GenerationError.invalidCategory }
        return output
    }
}
