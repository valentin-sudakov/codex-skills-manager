import Foundation

public enum IntegrationInstaller {
    public static func install(sourceDirectory: URL, codexHome: URL) throws {
        let files = ["SKILL.md", "update_summary.py", "post_tool.py"]
        let destination = codexHome.appendingPathComponent("skills/skills-manager", isDirectory: true)
        var bundledFiles: [String: Data] = [:]
        for name in files { bundledFiles[name] = try Data(contentsOf: sourceDirectory.appendingPathComponent(name)) }
        let hookFile = codexHome.appendingPathComponent("hooks.json")
        var document: [String: Any] = [:]
        var originalHooks: Data?
        if FileManager.default.fileExists(atPath: hookFile.path) {
            let old = try Data(contentsOf: hookFile)
            guard let json = try JSONSerialization.jsonObject(with: old) as? [String: Any] else { throw StoreError.invalidSummary }
            document = json
            originalHooks = old
        }
        guard document["hooks"] == nil || document["hooks"] is [String: Any] else { throw StoreError.invalidSummary }
        var hooks = document["hooks"] as? [String: Any] ?? [:]
        guard hooks["PostToolUse"] == nil || hooks["PostToolUse"] is [[String: Any]] else { throw StoreError.invalidSummary }
        var post = hooks["PostToolUse"] as? [[String: Any]] ?? []
        let script = destination.appendingPathComponent("post_tool.py").path
        let quoted = "'" + script.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let command = "/usr/bin/python3 " + quoted
        let already = post.contains { group in
            (group["hooks"] as? [[String: Any]])?.contains { ($0["command"] as? String) == command } ?? false
        }
        if !already {
            post.append(["matcher": "Bash|apply_patch|exec_command", "hooks": [["type": "command", "command": command, "timeout": 10, "statusMessage": "Checking for changed Codex skills"]]])
        }
        hooks["PostToolUse"] = post
        document["hooks"] = hooks
        let output = try JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys])
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        for name in files {
            let target = destination.appendingPathComponent(name)
            let bytes = bundledFiles[name]!
            if FileManager.default.fileExists(atPath: target.path) {
                let old = try Data(contentsOf: target)
                if old != bytes { try old.write(to: target.appendingPathExtension("bak"), options: .atomic) }
            }
            try bytes.write(to: target, options: .atomic)
        }
        if let originalHooks { try originalHooks.write(to: hookFile.appendingPathExtension("bak"), options: .atomic) }
        try output.write(to: hookFile, options: .atomic)
    }
}
