import Foundation
import CryptoKit

public struct SkillIdentity: Hashable, Codable, Identifiable, Sendable {
    public let rawValue: String
    public var id: String { rawValue }
    public static func user(relativePath: String) -> Self {
        .init(rawValue: "user:" + relativePath)
    }
    public static func plugin(pluginID: String, relativePath: String, version: String) -> Self {
        .init(rawValue: "plugin:" + pluginID + ":" + relativePath)
    }
}

public enum SkillSource: Hashable, Sendable {
    case user
    case plugin(id: String, version: String)

    public var label: String {
        switch self {
        case .user: "Мой навык"
        case .plugin(let id, _): "Плагин · " + id
        }
    }
}

public struct SkillRecord: Identifiable, Hashable, Sendable {
    public let identity: SkillIdentity
    public let name: String
    public let fileURL: URL
    public let source: SkillSource
    public let sourceHash: String
    public let headerDescription: String
    public var id: String { identity.rawValue }

    public init(identity: SkillIdentity, name: String, fileURL: URL, source: SkillSource, sourceHash: String, headerDescription: String) {
        self.identity = identity
        self.name = name
        self.fileURL = fileURL
        self.source = source
        self.sourceHash = sourceHash
        self.headerDescription = headerDescription
    }
}

public struct SkillCategory: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var description: String
    public var parentID: String?
    public var isBuiltIn: Bool
    public init(id: String, name: String, description: String, parentID: String? = nil, isBuiltIn: Bool = false) {
        self.id = id; self.name = name; self.description = description; self.parentID = parentID; self.isBuiltIn = isBuiltIn
    }
}

public enum CategoryError: Error, LocalizedError, Equatable {
    case emptyName, emptyDescription, duplicateName, invalidParent, notFound, cannotDeleteOther
    public var errorDescription: String? {
        switch self {
        case .emptyName: "Введите название категории."
        case .emptyDescription: "Введите описание категории."
        case .duplicateName: "Категория с таким названием уже существует на этом уровне."
        case .invalidParent: "Родительская категория не найдена."
        case .notFound: "Категория не найдена."
        case .cannotDeleteOther: "Категорию «Прочее» нельзя удалить."
        }
    }
}

public struct CategoryCatalog: Codable, Sendable {
    public var categories: [SkillCategory]
    public init(categories: [SkillCategory]) { self.categories = categories }

    @discardableResult public mutating func add(name: String, description: String, parentID: String?) throws -> SkillCategory {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDescription = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { throw CategoryError.emptyName }
        guard !cleanDescription.isEmpty else { throw CategoryError.emptyDescription }
        if let parentID, !categories.contains(where: { $0.id == parentID && $0.parentID == nil }) { throw CategoryError.invalidParent }
        if categories.contains(where: { $0.parentID == parentID && $0.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current) == cleanName.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current) }) { throw CategoryError.duplicateName }
        let item = SkillCategory(id: UUID().uuidString, name: cleanName, description: cleanDescription, parentID: parentID)
        categories.append(item)
        return item
    }

    public mutating func update(id: String, name: String, description: String) throws {
        guard let index = categories.firstIndex(where: { $0.id == id }) else { throw CategoryError.notFound }
        let parentID = categories[index].parentID
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDescription = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { throw CategoryError.emptyName }
        guard !cleanDescription.isEmpty else { throw CategoryError.emptyDescription }
        if categories.contains(where: { $0.id != id && $0.parentID == parentID && $0.name.localizedCaseInsensitiveCompare(cleanName) == .orderedSame }) { throw CategoryError.duplicateName }
        categories[index].name = cleanName
        categories[index].description = cleanDescription
    }

    public func isValidSelection(categoryID: String, subcategoryID: String?) -> Bool {
        guard categories.contains(where: { $0.id == categoryID && $0.parentID == nil }) else { return false }
        guard let subcategoryID else { return true }
        return categories.contains(where: { $0.id == subcategoryID && $0.parentID == categoryID })
    }

    public func category(id: String?) -> SkillCategory? { categories.first { $0.id == id } }
    public var roots: [SkillCategory] { categories.filter { $0.parentID == nil } }
    public func children(of id: String) -> [SkillCategory] { categories.filter { $0.parentID == id } }
    public static let seeded: Self = .init(categories: [
        .init(id: "design", name: "Дизайн", description: "Навыки для проектирования интерфейсов, графики и анимации.", isBuiltIn: true),
        .init(id: "design-interfaces", name: "Интерфейсы", description: "Создание и улучшение пользовательских интерфейсов.", parentID: "design", isBuiltIn: true),
        .init(id: "design-animation", name: "Анимация", description: "Движение интерфейсов и прокрутка сайтов.", parentID: "design", isBuiltIn: true),
        .init(id: "design-figma", name: "Figma", description: "Создание и редактирование макетов в Figma.", parentID: "design", isBuiltIn: true),
        .init(id: "development", name: "Разработка", description: "Навыки для реализации и сопровождения программного обеспечения.", isBuiltIn: true),
        .init(id: "development-frontend", name: "Фронтенд", description: "Разработка интерфейсов сайтов и приложений.", parentID: "development", isBuiltIn: true),
        .init(id: "development-backend", name: "Бэкенд", description: "Серверная логика, API и данные.", parentID: "development", isBuiltIn: true),
        .init(id: "development-security", name: "Безопасность", description: "Проверка и повышение безопасности программ.", parentID: "development", isBuiltIn: true),
        .init(id: "development-architecture", name: "Архитектура", description: "Проектирование систем и технических решений.", parentID: "development", isBuiltIn: true),
        .init(id: "product", name: "Продукт и аналитика", description: "Исследование требований, продукта и бизнеса.", isBuiltIn: true),
        .init(id: "content", name: "Контент и документы", description: "Создание документов, презентаций и материалов.", isBuiltIn: true),
        .init(id: "codex", name: "Инструменты Codex", description: "Настройка и использование Codex и его инструментов.", isBuiltIn: true),
        .init(id: "other", name: "Прочее", description: "Навыки, которым пока не подходит другая категория.", isBuiltIn: true)
    ])
}

public struct CategorySelection: Codable, Equatable, Sendable {
    public var categoryID: String
    public var subcategoryID: String?
    public init(categoryID: String, subcategoryID: String? = nil) { self.categoryID = categoryID; self.subcategoryID = subcategoryID }
}

public struct SummaryRecord: Codable, Equatable, Sendable {
    public var skillID: String
    public var sourceHash: String
    public var text: String
    public var proposedCategory: CategorySelection
    public var author: String
    public var updatedAt: Date
    public init(skillID: String, sourceHash: String, text: String, proposedCategory: CategorySelection, author: String, updatedAt: Date = Date()) {
        self.skillID = skillID; self.sourceHash = sourceHash; self.text = text; self.proposedCategory = proposedCategory; self.author = author; self.updatedAt = updatedAt
    }
}

public enum Hashing {
    public static func sha256(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    public static func sha256(_ text: String) -> String { sha256(Data(text.utf8)) }
}
