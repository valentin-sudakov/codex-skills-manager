import XCTest
@testable import SkillsCore

final class GenerationTests: XCTestCase {
    func testGeneratedSummaryUsesExistingCustomCategory() throws {
        var catalog = CategoryCatalog.seeded
        let custom = try catalog.add(name: "Исследования", description: "Проверка гипотез с пользователями.", parentID: nil)
        let json = """
        {"description":"Помогает исследовать пользователей и проверять гипотезы.","categoryID":"\(custom.id)","subcategoryID":null,"reason":"Задачи связаны с пользовательскими исследованиями."}
        """
        let output = try GeneratedSummary.parse(Data(json.utf8), catalog: catalog)
        XCTAssertEqual(output.selection.categoryID, custom.id)
        XCTAssertEqual(output.text, "Помогает исследовать пользователей и проверять гипотезы.")
    }

    func testGeneratedSummaryRejectsUnknownCategoryAndLongDescription() throws {
        let unknown = """
        {"description":"Помогает исследовать пользователей.","categoryID":"invented","subcategoryID":null,"reason":""}
        """
        XCTAssertThrowsError(try GeneratedSummary.parse(Data(unknown.utf8), catalog: .seeded))
        let tooLong = """
        {"description":"Раз. Два. Три. Четыре. Пять. Шесть.","categoryID":"other","subcategoryID":null,"reason":""}
        """
        XCTAssertThrowsError(try GeneratedSummary.parse(Data(tooLong.utf8), catalog: .seeded))
    }
}
