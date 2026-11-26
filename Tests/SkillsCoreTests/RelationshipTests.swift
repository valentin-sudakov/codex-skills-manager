import XCTest
@testable import SkillsCore

final class RelationshipTests: XCTestCase {
    func testFindsInstalledAndMissingReferencesWithoutTreatingSelfAsChild() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manager = try record("lead", in: folder, body: "Use $lead, then $analyst and $absent.\n| 1 | designer | Step |\n")
        let analyst = try record("analyst", in: folder, body: "# Analyst")
        let designer = try record("designer", in: folder, body: "# Designer")
        let graph = SkillRelationshipGraph.build(from: [manager, analyst, designer])
        XCTAssertEqual(Set(graph.children(of: manager.id).map(\.childName)), Set(["analyst", "absent", "designer"]))
        XCTAssertEqual(graph.children(of: manager.id).first { $0.childName == "analyst" }?.childID, analyst.id)
        XCTAssertNil(graph.children(of: manager.id).first { $0.childName == "absent" }?.childID)
        XCTAssertEqual(graph.rootManagers(in: [manager, analyst, designer]).map(\.name), ["lead"])
    }

    func testExportIncludesDescriptionsAndNestedLinksAndEscapesText() throws {
        let root = ExportSkill(id: "a", name: "Lead <A>", category: "Продукт", description: "Помогает & проверяет.", source: "Мой навык")
        let child = ExportSkill(id: "b", name: "Analyst", category: "Аналитика", description: nil, source: "Мой навык")
        let graph = SkillRelationshipGraph(links: [.init(parentID: "a", childID: "b", childName: "Analyst")])
        let html = SkillsExport.html(skills: [root, child], graph: graph)
        XCTAssertTrue(html.contains("Lead &lt;A&gt;"))
        XCTAssertTrue(html.contains("Помогает &amp; проверяет."))
        XCTAssertTrue(html.contains("Описание пока не создано."))
        XCTAssertTrue(html.contains("Связи между навыками"))
        XCTAssertFalse(html.contains("Lead <A>"))
    }

    func testCycleIsStillVisibleBesideIndependentManager() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let a = try record("a", in: folder, body: "$b")
        let b = try record("b", in: folder, body: "$a")
        let c = try record("c", in: folder, body: "$missing")
        let graph = SkillRelationshipGraph.build(from: [a, b, c])
        XCTAssertEqual(Set(graph.rootManagers(in: [a, b, c]).map(\.name)), Set(["a", "c"]))
    }

    func testArchiveContainsSkillFilesDescriptionsAndDiagram() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appendingPathComponent("lead", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let source = folder.appendingPathComponent("SKILL.md")
        try "---\nname: lead\n---\nUse $analyst".write(to: source, atomically: true, encoding: .utf8)
        let record = SkillRecord(identity: .user(relativePath: "lead/SKILL.md"), name: "lead", fileURL: source,
                                 source: .user, sourceHash: "hash", headerDescription: "")
        let detail = ExportSkill(id: record.id, name: "lead", category: "Продукт", description: "Руководит анализом.", source: "Мой навык")
        let archive = root.appendingPathComponent("export.zip")
        try SkillsArchive.write(to: archive, records: [record], details: [detail],
                                graph: .init(links: [.init(parentID: record.id, childID: nil, childName: "analyst")]))
        let extracted = root.appendingPathComponent("extracted")
        try FileManager.default.createDirectory(at: extracted, withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", archive.path, extracted.path]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        let package = extracted.appendingPathComponent("Skills Manager Export")
        let manifestData = try Data(contentsOf: package.appendingPathComponent("manifest.json"))
        let manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: manifestData) as? [String: Any])
        let entries = try XCTUnwrap(manifest["skills"] as? [[String: Any]])
        let html = try String(contentsOf: package.appendingPathComponent("index.html"), encoding: .utf8)
        XCTAssertEqual(entries.first?["id"] as? String, record.id)
        XCTAssertTrue(html.contains("Руководит анализом."))
        XCTAssertTrue(html.contains("analyst · не установлен"))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: package.appendingPathComponent("skills").path).count, 1)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: package.appendingPathComponent("descriptions").path).count, 1)
    }

    private func record(_ name: String, in folder: URL, body: String) throws -> SkillRecord {
        let file = folder.appendingPathComponent(name).appendingPathExtension("md")
        try body.write(to: file, atomically: true, encoding: .utf8)
        return SkillRecord(identity: .user(relativePath: "\(name)/SKILL.md"), name: name, fileURL: file, source: .user,
                           sourceHash: Hashing.sha256(body), headerDescription: "")
    }
}
