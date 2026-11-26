import XCTest
@testable import SkillsCore

final class IntegrationTests: XCTestCase {
    func testInvalidHooksDoesNotChangeExistingFileOrInstallSkill() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("bundle")
        let home = root.appendingPathComponent("codex")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        for name in ["SKILL.md", "post_tool.py", "update_summary.py"] {
            try "test".write(to: source.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        let hooksFile = home.appendingPathComponent("hooks.json")
        let original = Data(#"{"hooks":"unexpected format"}"#.utf8)
        try original.write(to: hooksFile)
        XCTAssertThrowsError(try IntegrationInstaller.install(sourceDirectory: source, codexHome: home))
        XCTAssertEqual(try Data(contentsOf: hooksFile), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: home.appendingPathComponent("skills/skills-manager/SKILL.md").path))
    }

    func testInstallerPreservesExistingHooksAndIsIdempotent() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("bundle")
        let home = root.appendingPathComponent("codex")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try "---\nname: skills-manager\n---".write(to: source.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)
        try "print('ok')".write(to: source.appendingPathComponent("post_tool.py"), atomically: true, encoding: .utf8)
        try "print('ok')".write(to: source.appendingPathComponent("update_summary.py"), atomically: true, encoding: .utf8)
        let existing = ["hooks": ["SessionStart": [["hooks": [["type": "command", "command": "echo existing"]]]]]]
        try JSONSerialization.data(withJSONObject: existing).write(to: home.appendingPathComponent("hooks.json"))
        try IntegrationInstaller.install(sourceDirectory: source, codexHome: home)
        try IntegrationInstaller.install(sourceDirectory: source, codexHome: home)
        let data = try Data(contentsOf: home.appendingPathComponent("hooks.json"))
        let value = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let hooks = try XCTUnwrap(value["hooks"] as? [String: Any])
        XCTAssertNotNil(hooks["SessionStart"])
        XCTAssertEqual((hooks["PostToolUse"] as? [[String: Any]])?.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: home.appendingPathComponent("skills/skills-manager/SKILL.md").path))
    }
}
