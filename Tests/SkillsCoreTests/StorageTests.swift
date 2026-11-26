import XCTest
@testable import SkillsCore

final class StorageTests: XCTestCase {
    func testSummaryAndCategoryRoundTripPreservesManualChanges() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = DataStore(rootURL: root)
        var catalog = try store.loadCatalog()
        let custom = try catalog.add(name: "Исследования", description: "Навыки для изучения пользователей.", parentID: nil)
        try store.saveCatalog(catalog)
        XCTAssertEqual(try store.loadCatalog().category(id: custom.id)?.description, "Навыки для изучения пользователей.")
        let skill = SkillRecord(identity: .user(relativePath: "mine/SKILL.md"), name: "mine", fileURL: root.appendingPathComponent("SKILL.md"), source: .user, sourceHash: "abc", headerDescription: "")
        let summary = SummaryRecord(skillID: skill.id, sourceHash: "abc", text: "Помогает исследовать пользователей.", proposedCategory: .init(categoryID: custom.id), author: "user")
        try store.saveSummary(summary, for: skill)
        XCTAssertEqual(try store.loadSummary(for: skill)?.text, summary.text)
        try store.saveOverrides([skill.id: .init(categoryID: custom.id)])
        XCTAssertEqual(try store.loadOverrides()[skill.id]?.categoryID, custom.id)
    }

    func testBrokenCatalogIsNotOverwrittenWithDefaults() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("categories.json")
        try Data("broken".utf8).write(to: file)
        let store = DataStore(rootURL: root)
        XCTAssertThrowsError(try store.loadCatalog())
        XCTAssertEqual(try Data(contentsOf: file), Data("broken".utf8))
    }

    func testMissingSkillSummaryRemainsAvailableForCleanup() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = DataStore(rootURL: root)
        let skill = SkillRecord(identity: .user(relativePath: "removed/SKILL.md"), name: "removed", fileURL: root.appendingPathComponent("SKILL.md"), source: .user, sourceHash: "abc", headerDescription: "")
        try store.saveSummary(.init(skillID: skill.id, sourceHash: "abc", text: "Описывает исчезнувший навык.", proposedCategory: .init(categoryID: "other"), author: "user"), for: skill)
        XCTAssertTrue(try store.orphanSummaries(knownSkillIDs: [skill.id]).isEmpty)
        let orphans = try store.orphanSummaries(knownSkillIDs: [])
        XCTAssertEqual(orphans.map(\.skillID), [skill.id])
        XCTAssertEqual(orphans.first?.text, "Описывает исчезнувший навык.")
    }
}
