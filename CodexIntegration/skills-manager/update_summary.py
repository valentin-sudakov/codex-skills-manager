#!/usr/bin/env python3
"""Write a Skills Manager summary using the app's on-disk format."""
import argparse
import hashlib
import json
import os
import pathlib
import re
import sys
import tempfile
from datetime import datetime, timezone


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--skill-file", required=True)
    parser.add_argument("--description", required=True)
    parser.add_argument("--category-id", required=True)
    parser.add_argument("--subcategory-id")
    parser.add_argument("--plugin-id")
    parser.add_argument("--plugin-root")
    parser.add_argument("--plugin-version")
    args = parser.parse_args()
    home = pathlib.Path(os.environ.get("CODEX_HOME", "~/.codex")).expanduser().resolve()
    source = pathlib.Path(args.skill_file).expanduser().resolve()
    categories_path = home / "skills-manager" / "categories.json"
    categories = json.loads(categories_path.read_text(encoding="utf-8"))["categories"]
    roots = {c["id"] for c in categories if c.get("parentID") is None}
    children = {c["id"]: c.get("parentID") for c in categories if c.get("parentID") is not None}
    if args.category_id not in roots or (args.subcategory_id and children.get(args.subcategory_id) != args.category_id):
        parser.error("Category ID is not in the current Skills Manager catalog")
    description = args.description.strip()
    if not re.search(r"[А-Яа-яЁё]", description) or not 1 <= len(re.findall(r"[.!?]", description)) <= 5:
        parser.error("Description must contain 1–5 Russian sentences")
    if args.plugin_id:
        if not args.plugin_root:
            parser.error("--plugin-root is required with --plugin-id")
        relative = source.relative_to(pathlib.Path(args.plugin_root).expanduser().resolve()).as_posix()
        skill_id = f"plugin:{args.plugin_id}:{relative}"
    else:
        relative = source.relative_to((home / "skills").resolve()).as_posix()
        skill_id = f"user:{relative}"
    name = source.parent.name
    try:
        for line in source.read_text(encoding="utf-8").splitlines():
            if line.startswith("name:"):
                name = line[5:].strip().strip("\"'")
                break
    except UnicodeDecodeError:
        pass
    slug = "".join(ch if ch.isalnum() or ch == "-" else "-" for ch in name.lower()).replace("--", "-") or "skill"
    short_hash = hashlib.sha256(skill_id.encode()).hexdigest()[:12]
    folder = home / "skills-manager" / "summaries"
    folder.mkdir(parents=True, exist_ok=True)
    target = folder / f"{slug}--{short_hash}.ru.md"
    if target.exists():
        first = target.read_text(encoding="utf-8").splitlines()[0]
        if first.startswith("<!-- skills-manager: "):
            metadata = json.loads(first[len("<!-- skills-manager: "):-len(" -->")])
            if metadata.get("author") == "user":
                print("Manual summary exists; not overwriting", file=sys.stderr)
                return 2
        backup = target.with_name(target.name + ".bak")
        backup.write_bytes(target.read_bytes())
    metadata = {
        "skillID": skill_id,
        "sourcePath": str(source),
        "pluginVersion": args.plugin_version,
        "sourceHash": hashlib.sha256(source.read_bytes()).hexdigest(),
        "proposedCategory": {"categoryID": args.category_id, "subcategoryID": args.subcategory_id},
        "author": "codex",
        "updatedAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    content = "<!-- skills-manager: " + json.dumps(metadata, ensure_ascii=False, separators=(",", ":"), sort_keys=True) + " -->\n\n" + description + "\n"
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=folder, delete=False) as handle:
        handle.write(content)
        temp_name = handle.name
    os.replace(temp_name, target)
    print(target)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
