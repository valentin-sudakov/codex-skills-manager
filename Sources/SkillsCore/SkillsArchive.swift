import Foundation

public enum SkillsArchive {
    public static func write(to destination: URL, records: [SkillRecord], details: [ExportSkill], graph: SkillRelationshipGraph) throws {
        let fileManager = FileManager.default
        let temporary = fileManager.temporaryDirectory.appendingPathComponent("skills-export-" + UUID().uuidString, isDirectory: true)
        let folder = temporary.appendingPathComponent("Skills Manager Export", isDirectory: true)
        defer { try? fileManager.removeItem(at: temporary) }
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let skillsFolder = folder.appendingPathComponent("skills", isDirectory: true)
        let descriptionsFolder = folder.appendingPathComponent("descriptions", isDirectory: true)
        try fileManager.createDirectory(at: skillsFolder, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: descriptionsFolder, withIntermediateDirectories: true)
        try SkillsExport.html(skills: details, graph: graph).write(to: folder.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)

        let detailsByID = Dictionary(uniqueKeysWithValues: details.map { ($0.id, $0) })
        var entries: [ArchiveEntry] = []
        for record in records {
            guard let detail = detailsByID[record.id] else { continue }
            let slug = record.name.lowercased().unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "-" ? String($0) : "-" }.joined()
            let filename = "\(slug.isEmpty ? "skill" : slug)--\(Hashing.sha256(record.id).prefix(10))"
            let relativeSkill = "skills/" + filename
            let relativeDescription = "descriptions/" + filename + ".ru.md"
            try fileManager.copyItem(at: record.fileURL.deletingLastPathComponent(), to: skillsFolder.appendingPathComponent(filename, isDirectory: true))
            let description = detail.description?.trimmingCharacters(in: .whitespacesAndNewlines)
            let text = description?.isEmpty == false ? description! : "Описание пока не создано."
            try ("# " + record.name + "\n\n" + text + "\n").write(to: descriptionsFolder.appendingPathComponent(filename + ".ru.md"), atomically: true, encoding: .utf8)
            entries.append(.init(id: record.id, name: record.name, category: detail.category, source: detail.source,
                                 skillPath: relativeSkill, descriptionPath: relativeDescription, descriptionAvailable: description?.isEmpty == false))
        }
        let manifest = ArchiveManifest(skills: entries, relationships: graph.links.map {
            .init(parentID: $0.parentID, childID: $0.childID, childName: $0.childName)
        })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: folder.appendingPathComponent("manifest.json"), options: .atomic)
        try "Откройте index.html для просмотра описаний и схемы связей. Папка skills содержит копии навыков, descriptions — их русские описания; manifest.json связывает файлы с исходными идентификаторами.\n".write(to: folder.appendingPathComponent("README.txt"), atomically: true, encoding: .utf8)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", "--keepParent", folder.path, destination.path]
        let errorPipe = Pipe()
        process.standardError = errorPipe
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(decoding: errorPipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            throw ArchiveError.creationFailed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}

public enum ArchiveError: Error, LocalizedError {
    case creationFailed(String)
    public var errorDescription: String? {
        switch self { case .creationFailed(let detail): "Не удалось создать архив: " + detail }
    }
}

private struct ArchiveManifest: Encodable {
    let skills: [ArchiveEntry]
    let relationships: [ArchiveRelationship]
}

private struct ArchiveEntry: Encodable {
    let id: String
    let name: String
    let category: String
    let source: String
    let skillPath: String
    let descriptionPath: String
    let descriptionAvailable: Bool
}

private struct ArchiveRelationship: Encodable {
    let parentID: String
    let childID: String?
    let childName: String
}
