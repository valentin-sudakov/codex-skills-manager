import Foundation

public struct ScanResult: Sendable {
    public var skills: [SkillRecord]
    public var warnings: [String]
    public init(skills: [SkillRecord], warnings: [String]) { self.skills = skills; self.warnings = warnings }
}

public enum SkillScanner {
    private struct PluginList: Decodable {
        var installed: [Plugin]
    }
    private struct Plugin: Decodable {
        var pluginId: String
        var version: String
        var enabled: Bool
        var installed: Bool
        var source: Source
        struct Source: Decodable { var path: String? }
    }

    public static func scan(userSkillsURL: URL, pluginListJSON: Data?) -> ScanResult {
        var skills: [SkillRecord] = []
        var warnings: [String] = []
        skills += scanDirectory(userSkillsURL, source: .user, identity: { relative in .user(relativePath: relative) }, warnings: &warnings)
        if let pluginListJSON {
            do {
                let list = try JSONDecoder().decode(PluginList.self, from: pluginListJSON)
                for plugin in list.installed where plugin.installed && plugin.enabled {
                    guard let path = plugin.source.path else { continue }
                    let root = URL(fileURLWithPath: path, isDirectory: true)
                    let source = SkillSource.plugin(id: plugin.pluginId, version: plugin.version)
                    skills += scanDirectory(root, source: source, identity: { relative in
                        .plugin(pluginID: plugin.pluginId, relativePath: relative, version: plugin.version)
                    }, warnings: &warnings, requireSkillsComponent: true)
                }
            } catch {
                warnings.append("Не удалось прочитать список активных плагинов Codex: \(error.localizedDescription)")
            }
        } else {
            warnings.append("Список активных плагинов недоступен; показаны только пользовательские навыки.")
        }
        var seen: Set<SkillIdentity> = []
        skills = skills.filter { seen.insert($0.identity).inserted }
        skills.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return ScanResult(skills: skills, warnings: warnings)
    }

    private static func scanDirectory(_ root: URL, source: SkillSource, identity: (String) -> SkillIdentity, warnings: inout [String], requireSkillsComponent: Bool = false) -> [SkillRecord] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: []) else {
            warnings.append("Не удалось открыть каталог: \(root.path)")
            return []
        }
        var found: [SkillRecord] = []
        for case let file as URL in enumerator where file.lastPathComponent == "SKILL.md" {
            let relative = String(file.path.dropFirst(root.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if requireSkillsComponent && !relative.split(separator: "/").contains("skills") { continue }
            do {
                let data = try Data(contentsOf: file)
                let body = String(decoding: data, as: UTF8.self)
                let header = parseHeader(body)
                let name = header.name.isEmpty ? file.deletingLastPathComponent().lastPathComponent : header.name
                found.append(SkillRecord(identity: identity(relative), name: name, fileURL: file, source: source, sourceHash: Hashing.sha256(data), headerDescription: header.description))
            } catch {
                warnings.append("Не удалось прочитать \(file.path): \(error.localizedDescription)")
            }
        }
        return found
    }

    private static func parseHeader(_ body: String) -> (name: String, description: String) {
        let lines = body.components(separatedBy: .newlines)
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return ("", "") }
        var name = "", description = ""
        for line in lines.dropFirst() {
            if line.trimmingCharacters(in: .whitespaces) == "---" { break }
            if line.hasPrefix("name:") { name = cleanValue(String(line.dropFirst(5))) }
            if line.hasPrefix("description:") { description = cleanValue(String(line.dropFirst(12))) }
        }
        return (name, description)
    }

    private static func cleanValue(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"")) || (trimmed.hasPrefix("'") && trimmed.hasSuffix("'")) {
            return String(trimmed.dropFirst().dropLast())
        }
        return trimmed
    }
}
