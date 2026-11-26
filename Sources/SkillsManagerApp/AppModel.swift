import Foundation
import Combine
import SkillsCore

@MainActor final class AppModel: ObservableObject {
    @Published private(set) var skills: [SkillRecord] = []
    @Published private(set) var relationships = SkillRelationshipGraph(links: [])
    @Published private(set) var catalog: CategoryCatalog = .seeded
    @Published private(set) var summaries: [String: SummaryRecord] = [:]
    @Published private(set) var orphanSummaries: [OrphanSummary] = []
    @Published private(set) var overrides: [String: CategorySelection] = [:]
    @Published private(set) var warnings: [String] = []
    @Published private(set) var isRefreshing = false
    @Published private(set) var generatingSkillID: String?
    @Published private(set) var batchRunning = false
    @Published private(set) var batchProgress: String?
    private var batchCancelRequested = false
    @Published var errorMessage: String?
    @Published private(set) var lastRefresh: Date?
    @Published var codexHomePath: String
    @Published var integrationMessage: String?

    private var dataStore: DataStore
    private let generator = CodexGenerator()

    init() {
        let custom = UserDefaults.standard.string(forKey: "CodexHomePath")
        let fromEnv = ProcessInfo.processInfo.environment["CODEX_HOME"]
        let defaultPath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex").path
        let path = custom ?? fromEnv ?? defaultPath
        codexHomePath = path
        dataStore = DataStore(rootURL: URL(fileURLWithPath: path).appendingPathComponent("skills-manager", isDirectory: true))
        do { catalog = try dataStore.loadCatalog(); overrides = try dataStore.loadOverrides() }
        catch { errorMessage = "Не удалось прочитать данные Skills Manager: \(error.localizedDescription)" }
        refresh()
    }

    var codexExecutable: URL? { CodexCLI.executable() }
    var generationModelName: String? { CodexCLI.generationModel(codexHome: URL(fileURLWithPath: codexHomePath)) }
    var dataFolder: URL { dataStore.rootURL }

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        let userURL = URL(fileURLWithPath: codexHomePath).appendingPathComponent("skills", isDirectory: true)
        let executable = codexExecutable
        Task {
            let result = await Task.detached(priority: .utility) {
                let (data, warning) = CodexCLI.pluginList(executable: executable)
                var scan = SkillScanner.scan(userSkillsURL: userURL, pluginListJSON: data)
                if let warning { scan.warnings.append(warning) }
                return (scan, SkillRelationshipGraph.build(from: scan.skills))
            }.value
            self.skills = result.0.skills
            self.relationships = result.1
            self.warnings = result.0.warnings
            self.reloadSummaries()
            self.lastRefresh = Date()
            self.isRefreshing = false
        }
    }

    func setCodexHome(_ path: String) {
        let expanded = (path as NSString).expandingTildeInPath
        codexHomePath = expanded
        UserDefaults.standard.set(expanded, forKey: "CodexHomePath")
        dataStore = DataStore(rootURL: URL(fileURLWithPath: expanded).appendingPathComponent("skills-manager", isDirectory: true))
        do { catalog = try dataStore.loadCatalog(); overrides = try dataStore.loadOverrides() }
        catch { errorMessage = "Не удалось прочитать данные: \(error.localizedDescription)" }
        refresh()
    }

    private func reloadSummaries() {
        var loaded: [String: SummaryRecord] = [:]
        var issues = warnings
        for skill in skills {
            do { loaded[skill.id] = try dataStore.loadSummary(for: skill) }
            catch { issues.append("\(skill.name): файл описания повреждён — \(error.localizedDescription)") }
        }
        summaries = loaded
        do { orphanSummaries = try dataStore.orphanSummaries(knownSkillIDs: Set(skills.map(\.id))) }
        catch { issues.append("Не удалось прочитать сохранённые описания отсутствующих навыков: \(error.localizedDescription)") }
        warnings = issues
    }

    func trashOrphan(_ orphan: OrphanSummary) {
        do { try dataStore.trashOrphan(orphan); orphanSummaries.removeAll { $0.id == orphan.id } }
        catch { errorMessage = "Не удалось переместить описание в Корзину: \(error.localizedDescription)" }
    }

    func summary(for skill: SkillRecord) -> SummaryRecord? { summaries[skill.id] }
    func isStale(_ skill: SkillRecord) -> Bool { summaries[skill.id].map { $0.sourceHash != skill.sourceHash } ?? false }

    func effectiveSelection(for skill: SkillRecord) -> CategorySelection {
        if let manual = overrides[skill.id], catalog.isValidSelection(categoryID: manual.categoryID, subcategoryID: manual.subcategoryID) { return manual }
        if let automatic = summaries[skill.id]?.proposedCategory, catalog.isValidSelection(categoryID: automatic.categoryID, subcategoryID: automatic.subcategoryID) { return automatic }
        return provisionalSelection(for: skill)
    }

    private func provisionalSelection(for skill: SkillRecord) -> CategorySelection {
        CategoryGuesser.guess(name: skill.name, description: skill.headerDescription)
    }

    func categoryPath(for skill: SkillRecord) -> String {
        let sel = effectiveSelection(for: skill)
        let root = catalog.category(id: sel.categoryID)?.name ?? "Прочее"
        guard let sub = catalog.category(id: sel.subcategoryID)?.name else { return root }
        return root + " › " + sub
    }

    func exportHTML(to url: URL) {
        do {
            try SkillsExport.html(skills: exportItems(), graph: relationships).write(to: url, atomically: true, encoding: .utf8)
        } catch { errorMessage = "Не удалось сохранить карту навыков: \(error.localizedDescription)" }
    }

    func exportArchive(to url: URL) {
        let records = skills
        let details = exportItems()
        let graph = relationships
        Task {
            do {
                try await Task.detached(priority: .utility) {
                    try SkillsArchive.write(to: url, records: records, details: details, graph: graph)
                }.value
            } catch { errorMessage = "Не удалось выгрузить навыки: \(error.localizedDescription)" }
        }
    }

    private func exportItems() -> [ExportSkill] {
        skills.map { skill in
            ExportSkill(id: skill.id, name: skill.name, category: categoryPath(for: skill),
                        description: summary(for: skill)?.text, source: skill.source.label)
        }
    }

    func saveCategory(id: String?, name: String, description: String, parentID: String?) -> Bool {
        do {
            var updated = catalog
            if let id { try updated.update(id: id, name: name, description: description) }
            else { try updated.add(name: name, description: description, parentID: parentID) }
            try dataStore.saveCatalog(updated)
            catalog = updated
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }

    func assign(_ selection: CategorySelection?, to skill: SkillRecord) {
        do {
            var updated = overrides
            if let selection {
                guard catalog.isValidSelection(categoryID: selection.categoryID, subcategoryID: selection.subcategoryID) else { throw GenerationError.invalidCategory }
                updated[skill.id] = selection
            } else { updated.removeValue(forKey: skill.id) }
            try dataStore.saveOverrides(updated)
            overrides = updated
        } catch { errorMessage = error.localizedDescription }
    }

    func deleteCategory(id: String, reassignTo targetID: String) -> Bool {
        guard id != "other", id != targetID, catalog.isValidSelection(categoryID: targetID, subcategoryID: nil), let target = catalog.category(id: id) else { errorMessage = "Выберите другую категорию для переноса навыков."; return false }
        let removedIDs = Set([id] + catalog.children(of: id).map(\.id))
        let newSelection = CategorySelection(categoryID: target.parentID ?? targetID)
        var updatedOverrides = overrides
        for skill in skills where removedIDs.contains(effectiveSelection(for: skill).subcategoryID ?? effectiveSelection(for: skill).categoryID) || removedIDs.contains(effectiveSelection(for: skill).categoryID) {
            updatedOverrides[skill.id] = newSelection
        }
        var updatedCatalog = catalog
        updatedCatalog.categories.removeAll { removedIDs.contains($0.id) }
        do {
            try dataStore.saveOverrides(updatedOverrides)
            try dataStore.saveCatalog(updatedCatalog)
            overrides = updatedOverrides
            catalog = updatedCatalog
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }

    func saveDescription(_ text: String, for skill: SkillRecord) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let sentences = trimmed.filter { ".!?".contains($0) }.count
        guard (1...5).contains(sentences), trimmed.range(of: "[А-Яа-яЁё]", options: .regularExpression) != nil else { errorMessage = "Введите 1–5 предложений на русском языке."; return false }
        let proposal = summaries[skill.id]?.proposedCategory ?? effectiveSelection(for: skill)
        let summary = SummaryRecord(skillID: skill.id, sourceHash: skill.sourceHash, text: trimmed, proposedCategory: proposal, author: "user")
        do { try dataStore.saveSummary(summary, for: skill); summaries[skill.id] = summary; return true }
        catch { errorMessage = error.localizedDescription; return false }
    }

    func generateDescription(for skill: SkillRecord) {
        guard generatingSkillID == nil else { return }
        guard let executable = codexExecutable else { errorMessage = CodexCLIError.missing.localizedDescription; return }
        generatingSkillID = skill.id
        let currentCatalog = catalog
        let selectedModel = generationModelName
        Task {
            do {
                let generated = try await generator.generate(skill: skill, catalog: currentCatalog, executable: executable, model: selectedModel)
                let summary = SummaryRecord(skillID: skill.id, sourceHash: skill.sourceHash, text: generated.text, proposedCategory: generated.selection, author: "codex")
                try dataStore.saveSummary(summary, for: skill)
                summaries[skill.id] = summary
            } catch is CancellationError {
                // The user stopped this generation.
            } catch { errorMessage = error.localizedDescription }
            generatingSkillID = nil
        }
    }

    func cancelGeneration() {
        Task { await generator.cancel() }
    }

    func generateMissingDescriptions() {
        let pending = skills.filter { summary(for: $0) == nil || isStale($0) }
        generateBatch(pending)
    }

    func reclassifyAutomatically(in categoryID: String) {
        let pending = skills.filter { skill in
            guard overrides[skill.id] == nil, summaries[skill.id]?.author != "user" else { return false }
            let selection = effectiveSelection(for: skill)
            return selection.categoryID == categoryID || selection.subcategoryID == categoryID
        }
        generateBatch(pending)
    }

    private func generateBatch(_ pending: [SkillRecord]) {
        guard !batchRunning, generatingSkillID == nil else { return }
        guard !pending.isEmpty else { return }
        guard let executable = codexExecutable else { errorMessage = CodexCLIError.missing.localizedDescription; return }
        batchRunning = true
        batchCancelRequested = false
        let currentCatalog = catalog
        let selectedModel = generationModelName
        Task {
            var completed = 0
            var failed = 0
            for skill in pending {
                if batchCancelRequested { break }
                if summary(for: skill)?.author == "user" { continue }
                generatingSkillID = skill.id
                batchProgress = "Обработка навыков: \(completed + failed + 1) из \(pending.count)"
                do {
                    let generated = try await generator.generate(skill: skill, catalog: currentCatalog, executable: executable, model: selectedModel)
                    let summary = SummaryRecord(skillID: skill.id, sourceHash: skill.sourceHash, text: generated.text, proposedCategory: generated.selection, author: "codex")
                    try dataStore.saveSummary(summary, for: skill)
                    summaries[skill.id] = summary
                    completed += 1
                } catch is CancellationError { break }
                catch { failed += 1 }
                generatingSkillID = nil
            }
            generatingSkillID = nil
            batchRunning = false
            batchProgress = "Создано: \(completed). Ошибок: \(failed)."
        }
    }

    func cancelBatch() {
        batchCancelRequested = true
        cancelGeneration()
    }

    func installIntegration() {
        guard let resources = Bundle.main.resourceURL else { errorMessage = "Ресурсы приложения не найдены."; return }
        let source = resources.appendingPathComponent("CodexIntegration/skills-manager", isDirectory: true)
        do {
            try IntegrationInstaller.install(sourceDirectory: source, codexHome: URL(fileURLWithPath: codexHomePath))
            integrationMessage = "Навык и хук установлены. Откройте в Codex раздел Hooks и подтвердите доверие к новому хуку."
            refresh()
        } catch { errorMessage = "Не удалось установить интеграцию: \(error.localizedDescription)" }
    }
}
