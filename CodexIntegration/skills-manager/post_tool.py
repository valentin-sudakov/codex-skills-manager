#!/usr/bin/env python3
"""PostToolUse reminder. It never runs a model or changes files."""
import json
import sys


def main() -> None:
    try:
        event = json.load(sys.stdin)
    except (ValueError, OSError):
        return
    tool_input = json.dumps(event.get("tool_input", {}), ensure_ascii=False)
    if "SKILL.md" not in tool_input:
        return
    if not any(word in tool_input for word in ("apply_patch", "cp ", "mv ", "git clone", "install", "write", "mkdir", "cat >")):
        return
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PostToolUse", "additionalContext": "If this tool call installed or changed a Codex SKILL.md, use the skills-manager skill to create or refresh its Russian summary using the current categories.json. Preserve manual summaries and categories. If the file was only read, do nothing."}}, ensure_ascii=False))


if __name__ == "__main__":
    main()
