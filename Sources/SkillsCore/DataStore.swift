import Foundation

public struct DataStore {
    public let rootURL: URL
    public init(rootURL: URL) { self.rootURL = rootURL }

    public func loadCatalog() throws -> CategoryCatalog {
        let file = rootURL.appendingPathComponent("categories.json")
        guard FileManager.default.fileExists(atPath: file.path) else {
            let seed = CategoryCatalog.seeded
            try saveCatalog(seed)
            return seed
        }
        return try decoder.decode(CategoryCatalog.self, from: Data(contentsOf: file))
    }

    public func saveCatalog(_ catalog: CategoryCatalog) throws {
        let file = rootURL.appendingPathComponent("categories.json")
        try ensureRoot()
        try backupIfPresent(file)
        try encoder.encode(catalog).write(to: file, options: .atomic)
    }

    public func loadOverrides() throws -> [String: CategorySelection] {
        let file = rootURL.appendingPathComponent("overrides.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return [:] }
        return try decoder.decode([String: CategorySelection].self, from: Data(contentsOf: file))
    }

    public func saveOverrides(_ overrides: [String: CategorySelection]) throws {
        let file = rootURL.appendingPathComponent("overrides.json")
        try ensureRoot()
        try backupIfPresent(file)
        try encoder.encode(overrides).write(to: file, options: .atomic)
    }

    public func summaryURL(for skill: SkillRecord) -> URL {
        let slug = skill.name.lowercased().unicodeScalars.map { scalar -> String in
            CharacterSet.alphanumerics.contains(scalar) || scalar == "-" ? String(scalar) : "-"
        }.joined().replacingOccurrences(of: "--", with: "-")
        let shortHash = String(Hashing.sha256(skill.id).prefix(12))
        return rootURL.appendingPathComponent("summaries", isDirectory: true).appendingPathComponent("\(slug.isEmpty ? "skill" : slug)--\(shortHash).ru.md")
    }

    public func loadSummary(for skill: SkillRecord) throws -> SummaryRecord? {
        let file = summaryURL(for: skill)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let text = try String(contentsOf: file, encoding: .utf8)
        guard let newline = text.firstIndex(of: "\n") else { throw StoreError.invalidSummary }
        let first = String(text[..<newline])
        let prefix = "<!-- skills-manager: "
        guard first.hasPrefix(prefix), first.hasSuffix(" -->") else { throw StoreError.invalidSummary }
        let json = String(first.dropFirst(prefix.count).dropLast(4))
        let meta = try decoder.decode(SummaryMetadata.self, from: Data(json.utf8))
        guard meta.skillID == skill.id else { throw StoreError.invalidSummary }
        let body = text[text.index(after: newline)...].trimmingCharacters(in: .whitespacesAndNewlines)
        return SummaryRecord(skillID: meta.skillID, sourceHash: meta.sourceHash, text: body, proposedCategory: meta.proposedCategory, author: meta.author, updatedAt: meta.updatedAt)
    }

    public func saveSummary(_ summary: SummaryRecord, for skill: SkillRecord) throws {
        guard summary.skillID == skill.id else { throw StoreError.invalidSummary }
        let folder = rootURL.appendingPathComponent("summaries", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = summaryURL(for: skill)
        try backupIfPresent(file)
        let pluginVersion: String?
        if case .plugin(_, let version) = skill.source { pluginVersion = version }
        else { pluginVersion = nil }
        let meta = SummaryMetadata(skillID: summary.skillID, sourcePath: skill.fileURL.path, pluginVersion: pluginVersion, sourceHash: summary.sourceHash, proposedCategory: summary.proposedCategory, author: summary.author, updatedAt: summary.updatedAt)
        let json = String(decoding: try metadataEncoder.encode(meta), as: UTF8.self)
        let markdown = "<!-- skills-manager: \(json) -->\n\n\(summary.text.trimmingCharacters(in: .whitespacesAndNewlines))\n"
        try Data(markdown.utf8).write(to: file, options: .atomic)
    }

    public func orphanSummaries(knownSkillIDs: Set<String>) throws -> [OrphanSummary] {
        let folder = rootURL.appendingPathComponent("summaries", isDirectory: true)
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasSuffix(".ru.md") }
            .compactMap { file in
                let content = try String(contentsOf: file, encoding: .utf8)
                guard let newline = content.firstIndex(of: "\n") else { throw StoreError.invalidSummary }
                let first = String(content[..<newline])
                let prefix = "<!-- skills-manager: "
                guard first.hasPrefix(prefix), first.hasSuffix(" -->") else { throw StoreError.invalidSummary }
                let json = String(first.dropFirst(prefix.count).dropLast(4))
                let metadata = try decoder.decode(SummaryMetadata.self, from: Data(json.utf8))
                guard !knownSkillIDs.contains(metadata.skillID) else { return nil }
                let body = String(content[content.index(after: newline)...]).trimmingCharacters(in: .whitespacesAndNewlines)
                return OrphanSummary(skillID: metadata.skillID, text: body, fileURL: file)
            }
            .sorted { $0.skillID < $1.skillID }
    }

    public func trashOrphan(_ orphan: OrphanSummary) throws {
        guard orphan.fileURL.deletingLastPathComponent() == rootURL.appendingPathComponent("summaries", isDirectory: true),
              orphan.fileURL.lastPathComponent.hasSuffix(".ru.md") else { throw StoreError.invalidSummary }
        try FileManager.default.trashItem(at: orphan.fileURL, resultingItemURL: nil)
    }

    private func ensureRoot() throws { try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true) }
    private func backupIfPresent(_ file: URL) throws {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let backup = file.appendingPathExtension("bak")
        if FileManager.default.fileExists(atPath: backup.path) { try FileManager.default.removeItem(at: backup) }
        try FileManager.default.copyItem(at: file, to: backup)
    }
    private var encoder: JSONEncoder { let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .iso8601; return e }
    private var metadataEncoder: JSONEncoder { let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; e.dateEncodingStrategy = .iso8601; return e }
    private var decoder: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
}

public struct OrphanSummary: Identifiable, Equatable {
    public var skillID: String
    public var text: String
    public var fileURL: URL
    public var id: String { skillID }
    public init(skillID: String, text: String, fileURL: URL) { self.skillID = skillID; self.text = text; self.fileURL = fileURL }
}

public enum StoreError: Error, LocalizedError { case invalidSummary
    public var errorDescription: String? { "Файл описания повреждён или относится к другому навыку." }
}

private struct SummaryMetadata: Codable {
    var skillID: String
    var sourcePath: String?
    var pluginVersion: String?
    var sourceHash: String
    var proposedCategory: CategorySelection
    var author: String
    var updatedAt: Date
}
