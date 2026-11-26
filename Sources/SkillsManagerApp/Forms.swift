import SwiftUI
import SkillsCore

struct SummaryEditorView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.presentationMode) private var presentation
    let skill: SkillRecord
    @State private var text = ""
    private var sentenceCount: Int { text.filter { ".!?".contains($0) }.count }
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Редактировать описание").font(.system(size: 19, weight: .semibold))
            Text("Кратко объясните назначение навыка на русском языке.").foregroundColor(.secondary)
            TextEditor(text: $text).font(.system(size: 13)).frame(height: 150).overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.secondary.opacity(0.3)))
            Text("\(sentenceCount) из 5 предложений").font(.system(size: 11)).foregroundColor(sentenceCount > 5 ? .red : .secondary)
            HStack { Spacer(); Button("Отмена") { presentation.wrappedValue.dismiss() }; Button("Сохранить") { if model.saveDescription(text, for: skill) { presentation.wrappedValue.dismiss() } }.disabled(sentenceCount < 1 || sentenceCount > 5) }
        }.padding(24).frame(width: 500)
            .onAppear { text = model.summary(for: skill)?.text ?? "" }
    }
}

struct CategoryEditorView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.presentationMode) private var presentation
    let request: CategoryEditorRequest
    @State private var name = ""
    @State private var detail = ""
    @State private var askReclassification = false
    private var existing: SkillCategory? { model.catalog.category(id: request.categoryID) }
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(existing == nil ? (request.parentID == nil ? "Создать категорию" : "Создать подкатегорию") : "Изменить категорию")
                .font(.system(size: 19, weight: .semibold))
            Text("Описание поможет вам и Codex правильно относить навыки к этой группе.").foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            if let parentID = request.parentID, let parent = model.catalog.category(id: parentID) { Text("Родительская категория: \(parent.name)").font(.system(size: 12)).foregroundColor(.secondary) }
            Text("Название *").font(.system(size: 12, weight: .semibold))
            TextField("Название категории", text: $name)
            Text("Описание *").font(.system(size: 12, weight: .semibold))
            TextEditor(text: $detail).font(.system(size: 13)).frame(height: 120).overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.secondary.opacity(0.3)))
            HStack { Spacer(); Button("Отмена") { presentation.wrappedValue.dismiss() }; Button(existing == nil ? "Создать" : "Сохранить") {
                let descriptionChanged = existing.map { $0.description != detail.trimmingCharacters(in: .whitespacesAndNewlines) } ?? false
                if model.saveCategory(id: request.categoryID, name: name, description: detail, parentID: request.parentID) {
                    if descriptionChanged { askReclassification = true }
                    else { presentation.wrappedValue.dismiss() }
                }
            }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
        }.padding(24).frame(width: 490).onAppear { name = existing?.name ?? ""; detail = existing?.description ?? "" }
            .alert(isPresented: $askReclassification) {
                Alert(title: Text("Перепроверить классификацию?"), message: Text("Codex заново рассмотрит навыки этой категории без ручных назначений и описаний. Это может использовать токены."), primaryButton: .default(Text("Перепроверить"), action: {
                    if let id = request.categoryID { model.reclassifyAutomatically(in: id) }
                    presentation.wrappedValue.dismiss()
                }), secondaryButton: .cancel(Text("Позже"), action: { presentation.wrappedValue.dismiss() }))
            }
    }
}

struct CategoryChooserView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.presentationMode) private var presentation
    let skill: SkillRecord
    @State private var categoryID = "other"
    @State private var subcategoryID = ""
    @State private var showCreate = false
    @State private var showCreateSubcategory = false
    private var selectedRoot: SkillCategory? { model.catalog.category(id: categoryID) }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Выбрать категорию").font(.system(size: 19, weight: .semibold))
            Text("Ручной выбор сохранится при повторном создании описания.").foregroundColor(.secondary)
            Picker("Категория", selection: Binding(get: { categoryID }, set: { categoryID = $0; subcategoryID = "" })) {
                ForEach(model.catalog.roots) { category in Text(category.name).tag(category.id) }
            }
            Picker("Подкатегория", selection: $subcategoryID) {
                Text("Без подкатегории").tag("")
                ForEach(model.catalog.children(of: categoryID)) { category in Text(category.name).tag(category.id) }
            }
            Button("+ Создать категорию") { showCreate = true }.buttonStyle(BorderlessButtonStyle())
            if categoryID != "other" {
                Button("+ Создать подкатегорию") { showCreateSubcategory = true }.buttonStyle(BorderlessButtonStyle())
            }
            if model.overrides[skill.id] != nil { Button("Вернуть автоматическую") { model.assign(nil, to: skill); presentation.wrappedValue.dismiss() }.buttonStyle(BorderlessButtonStyle()) }
            HStack { Spacer(); Button("Отмена") { presentation.wrappedValue.dismiss() }; Button("Применить") { model.assign(.init(categoryID: categoryID, subcategoryID: subcategoryID.isEmpty ? nil : subcategoryID), to: skill); presentation.wrappedValue.dismiss() } }
        }.padding(24).frame(width: 430)
            .onAppear { let current = model.effectiveSelection(for: skill); categoryID = current.categoryID; subcategoryID = current.subcategoryID ?? "" }
            .sheet(isPresented: $showCreate) { CategoryEditorView(request: .init(categoryID: nil, parentID: nil)).environmentObject(model) }
            .sheet(isPresented: $showCreateSubcategory) { CategoryEditorView(request: .init(categoryID: nil, parentID: categoryID)).environmentObject(model) }
    }
}

struct DeleteCategoryView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.presentationMode) private var presentation
    let category: SkillCategory
    @State private var targetID = "other"
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Удалить «\(category.name)»?").font(.system(size: 19, weight: .semibold))
            Text("Навыки этой категории нужно перенести. Описания навыков сохранятся.").foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            Picker("Перенести в", selection: $targetID) {
                ForEach(model.catalog.roots.filter { $0.id != category.id }) { root in Text(root.name).tag(root.id) }
            }
            HStack { Spacer(); Button("Отмена") { presentation.wrappedValue.dismiss() }; Button("Удалить и перенести") { if model.deleteCategory(id: category.id, reassignTo: targetID) { presentation.wrappedValue.dismiss() } }.foregroundColor(.red) }
        }.padding(24).frame(width: 460).onAppear { targetID = category.parentID ?? "other" }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.presentationMode) private var presentation
    @State private var path = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Настройки").font(.system(size: 19, weight: .semibold))
            Text("Домашний каталог Codex").font(.system(size: 12, weight: .semibold))
            TextField("~/.codex", text: $path)
            Text("Данные приложения будут находиться в подпапке skills-manager. Просмотр и ручное редактирование доступны без Codex CLI.")
                .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Codex CLI: \(model.codexExecutable?.path ?? "не найден")").font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary)
            Text("Модель для описаний: \(model.generationModelName ?? "из настроек Codex CLI")")
                .font(.system(size: 11)).foregroundColor(.secondary)
            Divider()
            Text("Интеграция с Codex").font(.system(size: 13, weight: .semibold))
            Text("Установит комплектный навык и необязательный хук. Codex попросит отдельно проверить доверие к хуку.").font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Установить интеграцию Codex") { model.installIntegration() }
            if let message = model.integrationMessage { Text(message).font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true) }
            HStack { Spacer(); Button("Закрыть") { presentation.wrappedValue.dismiss() }; Button("Сохранить") { model.setCodexHome(path); presentation.wrappedValue.dismiss() }.disabled(path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
        }.padding(24).frame(width: 520).onAppear { path = model.codexHomePath }
    }
}
