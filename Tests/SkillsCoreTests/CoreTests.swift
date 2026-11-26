import XCTest
@testable import SkillsCore

final class CoreTests: XCTestCase {
    func testCategoryRequiresDescriptionAndUniqueSiblingName() throws {
        var catalog = CategoryCatalog(categories: [])
        XCTAssertThrowsError(try catalog.add(name: "Исследования", description: "  ", parentID: nil))
        let first = try catalog.add(name: "Исследования", description: "Навыки для изучения пользователей.", parentID: nil)
        XCTAssertEqual(first.name, "Исследования")
        XCTAssertThrowsError(try catalog.add(name: "исследования", description: "Другое описание.", parentID: nil))
    }

    func testCategorySelectionRejectsUnknownOrWrongParent() throws {
        var catalog = CategoryCatalog(categories: [])
        let design = try catalog.add(name: "Дизайн", description: "Проектирование интерфейсов.", parentID: nil)
        let dev = try catalog.add(name: "Разработка", description: "Разработка программ.", parentID: nil)
        let motion = try catalog.add(name: "Анимация", description: "Движение интерфейсов.", parentID: design.id)
        XCTAssertTrue(catalog.isValidSelection(categoryID: design.id, subcategoryID: motion.id))
        XCTAssertFalse(catalog.isValidSelection(categoryID: dev.id, subcategoryID: motion.id))
        XCTAssertFalse(catalog.isValidSelection(categoryID: "missing", subcategoryID: nil))
    }

    func testPluginIdentityDoesNotChangeWithVersion() {
        let a = SkillIdentity.plugin(pluginID: "pages@market", relativePath: "skills/write-page/SKILL.md", version: "1.0")
        let b = SkillIdentity.plugin(pluginID: "pages@market", relativePath: "skills/write-page/SKILL.md", version: "2.0")
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, SkillIdentity.user(relativePath: "write-page/SKILL.md"))
    }
}
