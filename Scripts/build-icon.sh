#!/bin/zsh
set -euo pipefail
project_dir=${0:A:h:h}
cd "$project_dir"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
export CLANG_MODULE_CACHE_PATH=${CLANG_MODULE_CACHE_PATH:-/private/tmp/skills-manager-clang}
export SWIFT_MODULECACHE_PATH=${SWIFT_MODULECACHE_PATH:-/private/tmp/skills-manager-swift-modules}
swift Scripts/make-icon.swift Resources/AppIcon-1024.png
work_dir=$(mktemp -d /private/tmp/skills-manager-icon.XXXXXX)
trap 'rm -rf "$work_dir"' EXIT
for size in 16 32 64 128 256 512 1024; do
    sips -z "$size" "$size" Resources/AppIcon-1024.png --out "$work_dir/icon_${size}.png" >/dev/null
done
python3 Scripts/pack-icns.py "$work_dir" Resources/AppIcon.icns
