import Foundation

public struct ExportSkill: Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let description: String?
    public let source: String

    public init(id: String, name: String, category: String, description: String?, source: String) {
        self.id = id
        self.name = name
        self.category = category
        self.description = description
        self.source = source
    }
}

public enum SkillsExport {
    public static func html(skills: [ExportSkill], graph: SkillRelationshipGraph, date: Date = Date()) -> String {
        let ordered = skills.sorted {
            if $0.category != $1.category { return $0.category.localizedStandardCompare($1.category) == .orderedAscending }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        let byID = Dictionary(uniqueKeysWithValues: skills.map { ($0.id, $0) })
        let managers = Set(graph.links.map(\.parentID))
        let nested = Set(graph.links.compactMap(\.childID)).intersection(managers)
        var rootIDs = skills.map(\.id).filter { managers.contains($0) && !nested.contains($0) }
        var covered: Set<String> = []
        func visit(_ id: String) {
            guard covered.insert(id).inserted else { return }
            for child in graph.children(of: id) { if let target = child.childID { visit(target) } }
        }
        rootIDs.forEach { visit($0) }
        for id in skills.map(\.id) where managers.contains(id) && !covered.contains(id) {
            rootIDs.append(id)
            visit(id)
        }
        rootIDs.sort { (byID[$0]?.name ?? $0) < (byID[$1]?.name ?? $1) }
        let trees = rootIDs.map { "<div class=\"panel\"><ul class=\"tree\">" + tree(id: $0, byID: byID, graph: graph, visited: []) + "</ul></div>" }.joined(separator: "\n")
        let rows = ordered.map { skill in
            let description = skill.description?.trimmingCharacters(in: .whitespacesAndNewlines)
            let detail = description?.isEmpty == false ? escape(description!) : "Описание пока не создано."
            let status = description?.isEmpty == false ? "" : " missing"
            return "<article id=\"skill-\(anchor(skill.id))\" class=\"skill\(status)\"><div class=\"meta\">\(escape(skill.category)) · \(escape(skill.source))</div><h3>\(escape(skill.name))</h3><p>\(detail)</p></article>"
        }.joined(separator: "\n")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateStyle = .long
        formatter.timeStyle = .short
        let missingCount = skills.filter { $0.description?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true }.count
        return """
        <!doctype html>
        <html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
        <title>Карта навыков Codex</title>
        <style>
        :root{color-scheme:light dark;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;line-height:1.5}
        body{max-width:1100px;margin:auto;padding:36px 24px;background:#f5f6f8;color:#20242b}
        h1{font-size:30px;margin:0 0 4px}h2{font-size:20px;margin:36px 0 14px}h3{font-size:15px;margin:2px 0 8px}
        .muted,.meta{color:#68717e}.meta{font-size:12px}.intro{margin:0 0 24px}
        .panel,.skill{background:white;border:1px solid #e1e5ea;border-radius:12px;padding:16px 18px}
        .forest{display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:14px}
        .tree{margin:0;padding-left:18px;border-left:2px solid #b9c9e7;list-style:none}.tree li{position:relative;margin:10px 0}
        .tree li:before{content:"";position:absolute;left:-18px;top:12px;width:12px;border-top:2px solid #b9c9e7}
        .node{display:inline-block;padding:6px 10px;border:1px solid #d5dce7;border-radius:8px;background:#f9fbff;color:#244b86;text-decoration:none;font-weight:600}
        .node.unavailable{color:#777;border-style:dashed;background:#fafafa;font-weight:400}
        .skill-list{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:12px}
        .skill p{font-size:14px;margin:0}.skill.missing p{color:#8a6d30}
        @media(prefers-color-scheme:dark){body{background:#17191d;color:#eef0f3}.panel,.skill{background:#24272d;border-color:#3b4048}.node{background:#202e42;border-color:#425b7a;color:#bdd5ff}.node.unavailable{background:#292a2d;color:#a8a8a8}}
        @media print{body{background:white;color:black;padding:0}.panel,.skill{break-inside:avoid}.node{color:black}}
        </style></head><body>
        <h1>Карта навыков Codex</h1>
        <p class="intro muted">Экспортировано \(escape(formatter.string(from: date))). Навыков: \(skills.count). Без описания: \(missingCount).</p>
        <h2>Связи между навыками</h2>
        <p class="muted">Связи определены по явным упоминаниям в документации навыков. Пунктирный узел означает, что упомянутый навык не найден среди установленных. Динамический подбор навыков во время работы здесь не отображается.</p>
        <div class="forest">\(trees.isEmpty ? "<div class=\"panel\">Явные связи между навыками не найдены.</div>" : trees)</div>
        <h2>Все навыки</h2><div class="skill-list">\(rows)</div>
        </body></html>
        """
    }

    private static func tree(id: String, byID: [String: ExportSkill], graph: SkillRelationshipGraph, visited: Set<String>) -> String {
        guard let skill = byID[id] else { return "" }
        let link = "<a class=\"node\" href=\"#skill-\(anchor(id))\">\(escape(skill.name))</a>"
        if visited.contains(id) { return "<li>\(link) <span class=\"muted\">↩</span></li>" }
        let next = visited.union([id])
        let children = graph.children(of: id).map { child -> String in
            if let target = child.childID, byID[target] != nil { return tree(id: target, byID: byID, graph: graph, visited: next) }
            return "<li><span class=\"node unavailable\">\(escape(child.childName)) · не установлен</span></li>"
        }.joined()
        return "<li>\(link)\(children.isEmpty ? "" : "<ul class=\"tree\">\(children)</ul>")</li>"
    }

    private static func anchor(_ text: String) -> String { Hashing.sha256(text).prefix(16).description }
    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
}
