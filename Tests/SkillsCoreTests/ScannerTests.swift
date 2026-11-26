import XCTest
@testable import SkillsCore

final class ScannerTests: XCTestCase {
    func testScansUserAndOnlyEnabledPluginSkills() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let users = root.appendingPathComponent("skills")
        let active = root.appendingPathComponent("active")
        let disabled = root.appendingPathComponent("disabled")
        for (base, name) in [(users, "mine"), (active, "active-skill"), (disabled, "old-skill")] {
            let folder = base.appendingPathComponent("skills").appendingPathComponent(name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try "---\nname: \(name)\ndescription: Useful skill.\n---\n# Details".write(to: folder.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)
        }
        let plugins: [String: Any] = ["installed": [
            ["pluginId": "active@market", "version": "2", "enabled": true, "installed": true, "source": ["path": active.path]],
            ["pluginId": "old@market", "version": "1", "enabled": false, "installed": true, "source": ["path": disabled.path]]
        ]]
        let data = try JSONSerialization.data(withJSONObject: plugins)
        let result = SkillScanner.scan(userSkillsURL: users, pluginListJSON: data)
        XCTAssertEqual(Set(result.skills.map(\.name)), Set(["mine", "active-skill"]))
        XCTAssertFalse(result.skills.contains { $0.name == "old-skill" })
        XCTAssertTrue(result.warnings.isEmpty)
    }

    func testMalformedPluginListKeepsUserSkillsAndReportsWarning() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let users = root.appendingPathComponent("mine")
        try FileManager.default.createDirectory(at: users, withIntermediateDirectories: true)
        try "# Skill".write(to: users.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)
        let result = SkillScanner.scan(userSkillsURL: root, pluginListJSON: Data("invalid".utf8))
        XCTAssertEqual(result.skills.count, 1)
        XCTAssertFalse(result.warnings.isEmpty)
    }
}
