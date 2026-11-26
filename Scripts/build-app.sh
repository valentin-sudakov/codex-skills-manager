#!/bin/zsh
set -euo pipefail
project_dir=${0:A:h:h}
cd "$project_dir"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
export CLANG_MODULE_CACHE_PATH=${CLANG_MODULE_CACHE_PATH:-/private/tmp/skills-manager-clang}
cache_dir=${SKILLS_MANAGER_BUILD_CACHE:-/private/tmp/skills-manager-swiftpm}
scratch_dir=${SKILLS_MANAGER_BUILD_SCRATCH:-/private/tmp/skills-manager-build}
mkdir -p "$cache_dir" "$scratch_dir" "$CLANG_MODULE_CACHE_PATH"
swift build -c release --arch arm64 -debug-info-format none --disable-sandbox --cache-path "$cache_dir" --manifest-cache none --scratch-path "$scratch_dir"
binary_dir=$(swift build -c release --arch arm64 -debug-info-format none --disable-sandbox --cache-path "$cache_dir" --manifest-cache none --scratch-path "$scratch_dir" --show-bin-path)
app_dir="$project_dir/dist/Skills Manager.app"
rm -rf "$app_dir"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp "$binary_dir/SkillsManagerApp" "$app_dir/Contents/MacOS/SkillsManagerApp"
"$project_dir/Scripts/build-icon.sh"
cp "$project_dir/Resources/AppIcon.icns" "$app_dir/Contents/Resources/AppIcon.icns"
integration_dir="$app_dir/Contents/Resources/CodexIntegration/skills-manager"
mkdir -p "$integration_dir"
cp "$project_dir/CodexIntegration/skills-manager/SKILL.md" "$project_dir/CodexIntegration/skills-manager/update_summary.py" "$project_dir/CodexIntegration/skills-manager/post_tool.py" "$integration_dir/"
cat > "$app_dir/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>ru</string>
<key>CFBundleExecutable</key><string>SkillsManagerApp</string>
<key>CFBundleIdentifier</key><string>app.skillsmanager.local</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleName</key><string>Skills Manager</string>
<key>CFBundleDisplayName</key><string>Skills Manager</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.2.0</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>12.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --deep --sign - "$app_dir"
plutil -lint "$app_dir/Contents/Info.plist"
file "$app_dir/Contents/MacOS/SkillsManagerApp"
