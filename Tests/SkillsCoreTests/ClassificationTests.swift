import XCTest
@testable import SkillsCore

final class ClassificationTests: XCTestCase {
    func testBusinessConsultingIsProductEvenWhenDescriptionMentionsDesign() {
        let selection = CategoryGuesser.guess(name: "business-product-consulting", description: "Product strategy and design decisions")
        XCTAssertEqual(selection.categoryID, "product")
    }
    func testComputerUseIsCodexToolRatherThanInterfaceDesign() {
        let selection = CategoryGuesser.guess(name: "computer-use", description: "Control interfaces and design tools")
        XCTAssertEqual(selection.categoryID, "codex")
    }
    func testScrollSkillIsDesignAnimation() {
        let selection = CategoryGuesser.guess(name: "cinematic-scroll", description: "Build scroll driven sites")
        XCTAssertEqual(selection, CategorySelection(categoryID: "design", subcategoryID: "design-animation"))
    }
}
