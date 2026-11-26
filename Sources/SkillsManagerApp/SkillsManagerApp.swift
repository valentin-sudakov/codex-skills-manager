import SwiftUI
import AppKit

@main struct SkillsManagerApp: App {
    @StateObject private var model = AppModel()
    var body: some Scene {
        WindowGroup("Skills Manager") {
            MainView()
                .environmentObject(model)
                .frame(minWidth: 860, idealWidth: 1240, minHeight: 580, idealHeight: 760)
        }
        .commands {
            CommandMenu("Навыки") {
                Button("Поиск навыков") { SearchFocus.focus() }
                    .keyboardShortcut("f", modifiers: .command)
                Button("Обновить карту") { model.refresh() }
                    .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}

@MainActor private enum SearchFocus {
    static func focus() {
        guard let window = NSApp.keyWindow, let root = window.contentView,
              let field = findField(in: root) else { return }
        window.makeFirstResponder(field)
    }

    private static func findField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.placeholderString == "Поиск навыков" { return field }
        for child in view.subviews {
            if let field = findField(in: child) { return field }
        }
        return nil
    }
}
