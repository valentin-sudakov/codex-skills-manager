import Foundation

public struct SkillRelationship: Hashable, Sendable {
    public let parentID: String
    public let childID: String?
    public let childName: String

    public init(parentID: String, childID: String?, childName: String) {
        self.parentID = parentID
        self.childID = childID
        self.childName = childName
    }
}

public struct SkillRelationshipGraph: Sendable {
    public let links: [SkillRelationship]

    public init(links: [SkillRelationship]) { self.links = links }

    public func children(of skillID: String) -> [SkillRelationship] {
        links.filter { $0.parentID == skillID }
    }

    public func parents(of skillID: String) -> [SkillRelationship] {
        links.filter { $0.childID == skillID }
    }

    public func rootManagers(in skills: [SkillRecord]) -> [SkillRecord] {
        let managers = Set(links.map(\.parentID))
        let nestedManagers = Set(links.compactMap(\.childID)).intersection(managers)
        var roots = skills.filter { managers.contains($0.id) && !nestedManagers.contains($0.id) }
        var covered: Set<String> = []
        func visit(_ id: String) {
            guard covered.insert(id).inserted else { return }
            for child in children(of: id) { if let target = child.childID { visit(target) } }
        }
        roots.forEach { visit($0.id) }
        for manager in skills where managers.contains(manager.id) && !covered.contains(manager.id) {
            roots.append(manager)
            visit(manager.id)
        }
        return roots
    }

    public static func build(from skills: [SkillRecord]) -> Self {
        var byName: [String: [SkillRecord]] = [:]
        for skill in skills {
            byName[skill.name.lowercased(), default: []].append(skill)
        }
        let patterns = [
            #"\$([a-z][a-z0-9_-]*)\b"#,
            #"`([a-z][a-z0-9_-]*)`\s+skill\b"#,
            #"\|\s*\d+\s*\|\s*([a-z][a-z0-9_-]*)\s*\|"#,
            #"(?:^|/)skills/([a-z][a-z0-9_-]*)/SKILL\.md"#
        ].compactMap { try? NSRegularExpression(pattern: $0, options: [.anchorsMatchLines]) }
        var links: [SkillRelationship] = []
        for skill in skills {
            guard let body = try? String(contentsOf: skill.fileURL, encoding: .utf8) else { continue }
            let range = NSRange(body.startIndex..<body.endIndex, in: body)
            var referenced: Set<String> = []
            for pattern in patterns {
                for match in pattern.matches(in: body, range: range) {
                    guard let tokenRange = Range(match.range(at: 1), in: body) else { continue }
                    referenced.insert(String(body[tokenRange]).lowercased())
                }
            }
            for name in referenced.sorted() where name != skill.name.lowercased() {
                let matches = byName[name] ?? []
                let target = matches.count == 1 ? matches[0] : nil
                links.append(.init(parentID: skill.id, childID: target?.id, childName: target?.name ?? name))
            }
        }
        return .init(links: links.sorted {
            if $0.parentID != $1.parentID { return $0.parentID < $1.parentID }
            return $0.childName < $1.childName
        })
    }
}
