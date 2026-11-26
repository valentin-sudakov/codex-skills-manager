import Foundation

public enum CategoryGuesser {
    public static func guess(name: String, description: String) -> CategorySelection {
        let title = name.lowercased()
        func has(_ terms: [String]) -> Bool { terms.contains { title.contains($0) } }
        if has(["product", "business", "analys", "brainstorm", "consulting"]) { return .init(categoryID: "product") }
        if has(["computer-use", "control-chrome", "control-in-app", "statusline", "codex", "plugin", "skill-creator", "skill-installer", "openai-docs"]) { return .init(categoryID: "codex") }
        if has(["figma"]) { return .init(categoryID: "design", subcategoryID: "design-figma") }
        if has(["animation", "animate", "scroll", "lottie", "gsap", "motion"]) { return .init(categoryID: "design", subcategoryID: "design-animation") }
        if has(["security", "secure", "audit"]) { return .init(categoryID: "development", subcategoryID: "development-security") }
        if has(["architect", "system-design"]) { return .init(categoryID: "development", subcategoryID: "development-architecture") }
        if has(["frontend-design", "ui-ux", "impeccable", "design-taste", "imagegen"]) { return .init(categoryID: "design", subcategoryID: "design-interfaces") }
        if has(["frontend", "react", "html", "css"]) { return .init(categoryID: "development", subcategoryID: "development-frontend") }
        if has(["backend", "api", "database"]) { return .init(categoryID: "development", subcategoryID: "development-backend") }
        if has(["document", "pdf", "present", "spreadsheet", "content", "template", "pages", "visualize"]) { return .init(categoryID: "content") }
        if has(["design", "interface", "graphics"]) { return .init(categoryID: "design", subcategoryID: "design-interfaces") }
        let detail = description.lowercased()
        if detail.contains("codex") { return .init(categoryID: "codex") }
        return .init(categoryID: "other")
    }
}
