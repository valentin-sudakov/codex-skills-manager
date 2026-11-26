import SwiftUI
import Combine
import SkillsCore
import UniformTypeIdentifiers

struct MainView: View {
    @EnvironmentObject private var model: AppModel
    @State private var query = ""
    @State private var selectedCategoryID: String?
    @State private var selectedSkillID: String?
    @State private var missingOnly = false
    @State private var showOrphans = false
    @State private var showRelationships = false
    @State private var summaryEditorSkill: SkillRecord?
    @State private var categoryChooserSkill: SkillRecord?
    @State private var categoryEditor: CategoryEditorRequest?
    @State private var deletionCategory: SkillCategory?
    @State private var showSettings = false
    @State private var confirmRegenerate: SkillRecord?
    @State private var confirmBatch = false
    private let timer = Timer.publish(every: 12, on: .main, in: .common).autoconnect()

    private var activeAlert: Binding<AppAlert?> {
        Binding(get: {
            if let error = model.errorMessage { return .error(error) }
            if let skill = confirmRegenerate { return .regenerate(skill) }
            if confirmBatch { return .batch }
            return nil
        }, set: { value in
            if value == nil { model.errorMessage = nil; confirmRegenerate = nil; confirmBatch = false }
        })
    }

    private var selectedSkill: SkillRecord? { model.skills.first { $0.id == selectedSkillID } }
    private var visibleSkills: [SkillRecord] {
        model.skills.filter { skill in
            if missingOnly && model.summary(for: skill) != nil && !model.isStale(skill) { return false }
            if let id = selectedCategoryID {
                let selection = model.effectiveSelection(for: skill)
                if selection.categoryID != id && selection.subcategoryID != id { return false }
            }
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return true }
            let category = model.categoryPath(for: skill)
            let selection = model.effectiveSelection(for: skill)
            let categoryDescription = [model.catalog.category(id: selection.categoryID)?.description, model.catalog.category(id: selection.subcategoryID)?.description].compactMap { $0 }.joined(separator: " ")
            return [skill.name, model.summary(for: skill)?.text ?? "", category, categoryDescription].contains { $0.localizedCaseInsensitiveContains(trimmed) }
        }
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                toolbar
                Divider()
                HStack(spacing: 0) {
                    sidebar.frame(width: 226)
                    Divider()
                    if geometry.size.width < 1020 && selectedSkill != nil {
                        inspector(compact: true).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        content.frame(maxWidth: .infinity, maxHeight: .infinity)
                        if geometry.size.width >= 1020 {
                            Divider()
                            inspector(compact: false).frame(width: 350)
                        }
                    }
                }
                if !model.warnings.isEmpty { warningBar }
            }
            .background(Color(NSColor.windowBackgroundColor))
            .sheet(item: $summaryEditorSkill) { skill in SummaryEditorView(skill: skill).environmentObject(model) }
            .sheet(item: $categoryChooserSkill) { skill in CategoryChooserView(skill: skill).environmentObject(model) }
            .sheet(item: $categoryEditor) { request in CategoryEditorView(request: request).environmentObject(model) }
            .sheet(item: $deletionCategory) { category in DeleteCategoryView(category: category).environmentObject(model) }
            .sheet(isPresented: $showSettings) { SettingsView().environmentObject(model) }
            .alert(item: activeAlert) { request in
                switch request {
                case .error(let message):
                    return Alert(title: Text("Не удалось выполнить действие"), message: Text(message), dismissButton: .default(Text("Понятно")))
                case .regenerate(let skill):
                    return Alert(title: Text("Заменить ручное описание?"), message: Text("Текущий текст сохранён вами. Codex создаст новую версию; прежняя останется в резервной копии файла."), primaryButton: .default(Text("Создать заново"), action: { model.generateDescription(for: skill) }), secondaryButton: .cancel(Text("Отмена")))
                case .batch:
                    return Alert(title: Text("Создать недостающие описания?"), message: Text("Codex последовательно изучит навыки. Это может занять время и использовать токены. Процесс можно остановить."), primaryButton: .default(Text("Начать"), action: { model.generateMissingDescriptions() }), secondaryButton: .cancel(Text("Отмена")))
                }
            }
            .onReceive(timer) { _ in model.refresh() }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Text("Skill Map").font(.system(size: 13, weight: .semibold)).frame(width: 200, alignment: .leading)
            Text(showRelationships ? "Связи навыков" : (showOrphans ? "Источник не найден" : selectedCategoryID.flatMap { model.catalog.category(id: $0)?.name } ?? (missingOnly ? "Нужны описания" : "Все навыки")))
                .font(.system(size: 13)).foregroundColor(.secondary)
            Spacer()
            if model.batchRunning {
                Text(model.batchProgress ?? "Codex обрабатывает навыки…").font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
                Button("Остановить") { model.cancelBatch() }.buttonStyle(BorderlessButtonStyle())
            }
            TextField("Поиск навыков", text: $query).textFieldStyle(RoundedBorderTextFieldStyle()).frame(width: 230)
            Menu {
                Button("Отчёт с описаниями (HTML)") { exportSkills(archive: false) }
                Button("Навыки и схема (ZIP)") { exportSkills(archive: true) }
            } label: { Image(systemName: "square.and.arrow.up") }
                .menuStyle(BorderlessButtonMenuStyle()).help("Экспортировать навыки")
            Button(action: { model.refresh() }) { Image(systemName: "arrow.clockwise") }
                .buttonStyle(BorderlessButtonStyle()).help("Обновить карту")
            Button(action: { showSettings = true }) { Image(systemName: "gearshape") }
                .buttonStyle(BorderlessButtonStyle()).help("Настройки")
        }
        .padding(.horizontal, 16).frame(height: 48)
    }

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 3) {
                Text("Библиотека").font(.system(size: 11, weight: .medium)).foregroundColor(.secondary).padding(.horizontal, 12).padding(.top, 18).padding(.bottom, 6)
                sideButton("Все навыки", count: model.skills.count, selected: selectedCategoryID == nil && !missingOnly && !showOrphans && !showRelationships) { selectedCategoryID = nil; missingOnly = false; showOrphans = false; showRelationships = false; selectedSkillID = nil }
                sideButton("Нужны описания", count: model.skills.filter { model.summary(for: $0) == nil || model.isStale($0) }.count, selected: missingOnly) { selectedCategoryID = nil; missingOnly = true; showOrphans = false; showRelationships = false; selectedSkillID = nil }
                sideButton("Связи навыков", count: model.relationships.links.count, selected: showRelationships) { selectedCategoryID = nil; missingOnly = false; showOrphans = false; showRelationships = true; selectedSkillID = nil }
                if !model.orphanSummaries.isEmpty {
                    sideButton("Источник не найден", count: model.orphanSummaries.count, selected: showOrphans) { selectedCategoryID = nil; missingOnly = false; showOrphans = true; showRelationships = false; selectedSkillID = nil }
                }
                Text("Категории").font(.system(size: 11, weight: .medium)).foregroundColor(.secondary).padding(.horizontal, 12).padding(.top, 24).padding(.bottom, 6)
                ForEach(model.catalog.roots) { category in
                    sideButton(category.name, count: count(for: category.id), selected: selectedCategoryID == category.id) { selectedCategoryID = category.id; missingOnly = false; showOrphans = false; showRelationships = false; selectedSkillID = nil }
                    ForEach(model.catalog.children(of: category.id)) { sub in
                        sideButton(sub.name, count: count(for: sub.id), selected: selectedCategoryID == sub.id, indent: 20) { selectedCategoryID = sub.id; missingOnly = false; showOrphans = false; showRelationships = false; selectedSkillID = nil }
                    }
                }
                Button(action: { categoryEditor = .init(categoryID: nil, parentID: nil) }) {
                    Label("Создать категорию", systemImage: "plus").font(.system(size: 12))
                }.buttonStyle(BorderlessButtonStyle()).padding(.horizontal, 12).padding(.top, 15)
                Spacer(minLength: 20)
            }
            .padding(.horizontal, 8)
        }
        .background(Color(NSColor.controlBackgroundColor))
    }

    private func sideButton(_ title: String, count: Int, selected: Bool, indent: CGFloat = 0, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).lineLimit(1)
                Spacer(minLength: 4)
                Text("\(count)").font(.system(size: 11)).foregroundColor(selected ? Color.accentColor : .secondary)
            }
            .font(.system(size: 12, weight: selected ? .semibold : .regular))
            .padding(.leading, 12 + indent).padding(.trailing, 10).frame(height: 29)
            .foregroundColor(selected ? .accentColor : .primary)
            .background(selected ? Color.accentColor.opacity(0.14) : Color.clear)
            .cornerRadius(6)
        }.buttonStyle(PlainButtonStyle())
    }

    private func count(for id: String) -> Int {
        model.skills.filter { skill in let s = model.effectiveSelection(for: skill); return s.categoryID == id || s.subcategoryID == id }.count
    }

    private var content: some View {
        Group {
            if showRelationships {
                RelationshipsView(selectedSkillID: $selectedSkillID).environmentObject(model)
            } else {
                libraryContent
            }
        }
    }

    private var libraryContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if showOrphans {
                    Text("Источник не найден").font(.system(size: 22, weight: .semibold))
                    Text("Описания сохранены, хотя исходные навыки больше не обнаружены.").font(.system(size: 12)).foregroundColor(.secondary).padding(.top, 2).padding(.bottom, 20)
                    ForEach(model.orphanSummaries) { orphan in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(orphan.skillID).font(.system(size: 14, weight: .semibold))
                            Text(orphan.text).font(.system(size: 12)).foregroundColor(.secondary)
                            Button("Переместить описание в Корзину") { model.trashOrphan(orphan) }
                                .buttonStyle(BorderlessButtonStyle())
                        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(NSColor.controlBackgroundColor)).cornerRadius(9).padding(.bottom, 10)
                    }
                } else {
                Text(selectedCategoryID.flatMap { model.catalog.category(id: $0)?.name } ?? (missingOnly ? "Нужны описания" : "Карта навыков"))
                    .font(.system(size: 22, weight: .semibold))
                Text(selectedCategoryID.flatMap { model.catalog.category(id: $0)?.description } ?? (missingOnly ? "Навыки без описания или с изменённой документацией." : "Категории → подкатегории → навыки"))
                    .font(.system(size: 12)).foregroundColor(.secondary).padding(.top, 2).padding(.bottom, 22)
                if missingOnly {
                    HStack {
                        if !model.batchRunning { Button("Создать все описания") { confirmBatch = true } }
                        if let progress = model.batchProgress { Text(progress).font(.system(size: 11)).foregroundColor(.secondary) }
                    }.padding(.bottom, 14)
                }
                if let id = selectedCategoryID, let category = model.catalog.category(id: id) {
                    HStack {
                        Button("Изменить категорию") { categoryEditor = .init(categoryID: category.id, parentID: category.parentID) }
                        if category.parentID == nil { Button("Создать подкатегорию") { categoryEditor = .init(categoryID: nil, parentID: category.id) } }
                    }.padding(.bottom, 14)
                }
                if visibleSkills.isEmpty { emptyState }
                else if let selectedCategoryID { categoryContent(selectedCategoryID) }
                else {
                    ForEach(model.catalog.roots) { root in
                        if visibleSkills.contains(where: { model.effectiveSelection(for: $0).categoryID == root.id }) {
                            groupHeader(root.name, count: visibleSkills.filter { model.effectiveSelection(for: $0).categoryID == root.id }.count)
                            categoryGroups(root.id)
                        }
                    }
                }
                }
            }
            .padding(.horizontal, 26).padding(.top, 23).padding(.bottom, 30)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 9) {
            Image(systemName: query.isEmpty ? "square.grid.2x2" : "magnifyingglass").font(.system(size: 28)).foregroundColor(.secondary)
            Text(query.isEmpty ? (model.skills.isEmpty ? "Навыков пока нет" : "В этом разделе пока нет навыков") : "Ничего не найдено").font(.system(size: 17, weight: .semibold))
            Text(query.isEmpty ? "Проверьте каталог Codex или обновите карту." : "Попробуйте другой запрос или очистите поиск.").foregroundColor(.secondary)
            Button(query.isEmpty ? "Обновить карту" : "Очистить поиск") { if query.isEmpty { model.refresh() } else { query = "" } }
        }.frame(maxWidth: .infinity, minHeight: 360)
    }

    private func categoryContent(_ id: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let category = model.catalog.category(id: id), category.parentID == nil { groupHeader(category.name, count: visibleSkills.count) }
            categoryGroups(id)
        }
    }

    private func categoryGroups(_ id: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            let subcategories = model.catalog.children(of: id)
            if !subcategories.isEmpty {
                ForEach(subcategories) { sub in
                    let items = visibleSkills.filter { model.effectiveSelection(for: $0).subcategoryID == sub.id }
                    if !items.isEmpty {
                        Text(sub.name).font(.system(size: 12)).foregroundColor(.secondary).padding(.top, 19).padding(.bottom, 10)
                        skillGrid(items)
                    }
                }
            }
            let direct = visibleSkills.filter { skill in
                let selection = model.effectiveSelection(for: skill)
                return selection.subcategoryID == nil && selection.categoryID == id
            }
            if !direct.isEmpty {
                if !subcategories.isEmpty { Text("Без подкатегории").font(.system(size: 12)).foregroundColor(.secondary).padding(.top, 19).padding(.bottom, 10) }
                skillGrid(direct)
            }
            if subcategories.isEmpty && model.catalog.category(id: id)?.parentID != nil { skillGrid(visibleSkills) }
        }
    }

    private func groupHeader(_ name: String, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).font(.system(size: 18, weight: .semibold))
            Text("\(count)").font(.system(size: 17, weight: .semibold))
            Spacer()
        }.padding(.top, 5).padding(.bottom, 8).overlay(Rectangle().fill(Color.secondary.opacity(0.25)).frame(height: 1), alignment: .bottom).padding(.bottom, 5)
    }

    private func skillGrid(_ items: [SkillRecord]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 175, maximum: 260), spacing: 12)], alignment: .leading, spacing: 12) {
            ForEach(items) { skill in
                Button(action: { selectedSkillID = skill.id }) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(skill.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        Text(model.summary(for: skill) == nil ? "Нужно описание" : (model.isStale(skill) ? "Описание требует проверки" : model.summary(for: skill)?.text ?? ""))
                            .font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                    .padding(.horizontal, 13).padding(.vertical, 10)
                    .background(Color(NSColor.controlBackgroundColor))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(selectedSkillID == skill.id ? Color.accentColor : Color.secondary.opacity(0.22), lineWidth: selectedSkillID == skill.id ? 2 : 1))
                    .cornerRadius(9)
                }
                .buttonStyle(PlainButtonStyle())
                .help(skill.name)
            }
        }.padding(.bottom, 20)
    }

    private func inspector(compact: Bool) -> some View {
        ScrollView {
            if compact { Button(showRelationships ? "‹ К связям навыков" : "‹ К карте навыков") { selectedSkillID = nil }.buttonStyle(BorderlessButtonStyle()).padding(.leading, 26).padding(.top, 18).frame(maxWidth: .infinity, alignment: .leading) }
            if let skill = selectedSkill { skillInspector(skill) }
            else if let id = selectedCategoryID, let category = model.catalog.category(id: id) { categoryInspector(category) }
            else {
                VStack(alignment: .leading, spacing: 9) {
                    Text("Выберите навык").font(.system(size: 17, weight: .semibold))
                    Text(showRelationships ? "Выберите элемент схемы, чтобы увидеть описание навыка и его категорию." : "Здесь появятся его назначение, категория и доступные действия.").foregroundColor(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(26)
            }
        }.background(Color(NSColor.controlBackgroundColor))
    }

    private func skillInspector(_ skill: SkillRecord) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.categoryPath(for: skill)).font(.system(size: 11)).foregroundColor(.secondary)
            Text(skill.name).font(.system(size: 21, weight: .semibold)).padding(.top, 8)
            Text(skill.source.label).font(.system(size: 11)).foregroundColor(.accentColor).padding(.top, 7)
            sectionDivider()
            Text("Описание").font(.system(size: 13, weight: .semibold)).padding(.bottom, 8)
            if model.generatingSkillID == skill.id {
                ProgressView("Codex изучает навык…").padding(.bottom, 12)
                Button("Остановить") { model.cancelGeneration() }
            } else if let summary = model.summary(for: skill) {
                if model.isStale(skill) { Text("Описание требует проверки").font(.system(size: 11)).foregroundColor(.orange).padding(.bottom, 7) }
                Text(summary.text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 14)
                Button(model.isStale(skill) ? "Обновить описание" : "Редактировать описание") {
                    if model.isStale(skill) { requestGeneration(for: skill) } else { summaryEditorSkill = skill }
                }
                if model.isStale(skill) { Button("Редактировать вручную") { summaryEditorSkill = skill }.buttonStyle(BorderlessButtonStyle()).padding(.top, 9) }
                else { Button("Создать заново через Codex") { requestGeneration(for: skill) }.buttonStyle(BorderlessButtonStyle()).padding(.top, 9) }
            } else {
                Text("Описания пока нет. Codex изучит документацию навыка и предложит категорию.").font(.system(size: 12)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 12)
                Button("Создать описание") { model.generateDescription(for: skill) }
                Button("Написать вручную") { summaryEditorSkill = skill }.buttonStyle(BorderlessButtonStyle()).padding(.top, 9)
            }
            sectionDivider()
            Text("Категория").font(.system(size: 13, weight: .semibold)).padding(.bottom, 8)
            Text(model.categoryPath(for: skill)).font(.system(size: 12))
            if model.overrides[skill.id] != nil { Text("Выбрано вручную").font(.system(size: 11)).foregroundColor(.secondary).padding(.top, 5) }
            Button("Изменить категорию") { categoryChooserSkill = skill }.buttonStyle(BorderlessButtonStyle()).padding(.top, 11)
            sectionDivider()
            Text("Источник").font(.system(size: 13, weight: .semibold)).padding(.bottom, 8)
            Text(skill.fileURL.deletingLastPathComponent().path).font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary).textSelection(.enabled)
        }.padding(26).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func requestGeneration(for skill: SkillRecord) {
        if model.summary(for: skill)?.author == "user" { confirmRegenerate = skill }
        else { model.generateDescription(for: skill) }
    }

    private func categoryInspector(_ category: SkillCategory) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(category.parentID == nil ? "Категория" : "Подкатегория").font(.system(size: 11)).foregroundColor(.secondary)
            Text(category.name).font(.system(size: 21, weight: .semibold)).padding(.top, 8)
            sectionDivider()
            Text("Описание").font(.system(size: 13, weight: .semibold)).padding(.bottom, 8)
            Text(category.description).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            sectionDivider()
            Text("\(count(for: category.id)) навыков").font(.system(size: 12)).padding(.bottom, 14)
            Button("Изменить категорию") { categoryEditor = .init(categoryID: category.id, parentID: category.parentID) }
            if category.parentID == nil { Button("Создать подкатегорию") { categoryEditor = .init(categoryID: nil, parentID: category.id) }.buttonStyle(BorderlessButtonStyle()).padding(.top, 12) }
            if category.id != "other" { Button("Удалить категорию") { deletionCategory = category }.buttonStyle(BorderlessButtonStyle()).foregroundColor(.red).padding(.top, 18) }
        }.padding(26).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sectionDivider() -> some View { Divider().padding(.vertical, 22) }

    private func exportSkills(archive: Bool) {
        let panel = NSSavePanel()
        panel.title = archive ? "Выгрузка навыков" : "Экспорт карты навыков"
        panel.nameFieldStringValue = archive ? "Навыки Codex.zip" : "Карта навыков Codex.html"
        panel.allowedContentTypes = archive ? [.zip] : [.html]
        panel.canCreateDirectories = true
        panel.begin { response in
            if response == .OK, let url = panel.url {
                if archive { model.exportArchive(to: url) }
                else { model.exportHTML(to: url) }
            }
        }
    }
    private var warningBar: some View {
        HStack { Image(systemName: "exclamationmark.triangle"); Text(model.warnings.first ?? "").lineLimit(1); Spacer() }
            .font(.system(size: 11)).foregroundColor(.secondary).padding(.horizontal, 12).frame(height: 25)
            .background(Color.orange.opacity(0.08))
    }
}

struct CategoryEditorRequest: Identifiable {
    let id = UUID()
    let categoryID: String?
    let parentID: String?
}

private enum AppAlert: Identifiable {
    case error(String)
    case regenerate(SkillRecord)
    case batch
    var id: String {
        switch self {
        case .error: "error"
        case .regenerate(let skill): "regenerate-" + skill.id
        case .batch: "batch"
        }
    }
}
