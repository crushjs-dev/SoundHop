#!/bin/zsh
# Builds build/SoundHop.app. Pass "install" to also copy it to /Applications and open it.
# UPDATE_REPO=owner/repo overrides the GitHub repository checked for updates.
set -euo pipefail
cd "${0:A:h}"

flags=(-c release --arch arm64 --arch x86_64)
swift build $flags
app=build/SoundHop.app
version="${VERSION:-$(<VERSION)}"
repo="${UPDATE_REPO-crushjs-dev/SoundHop}"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp "$(swift build $flags --show-bin-path)/SoundHop" "$app/Contents/MacOS/"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>local.soundhop</string>
    <key>CFBundleName</key><string>SoundHop</string>
    <key>CFBundleExecutable</key><string>SoundHop</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>SHUpdateRepository</key><string>$repo</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
echo "Built $app"

if [[ "${1:-}" == install ]]; then
    pkill -x SoundHop || true
    rm -rf /Applications/SoundHop.app
    cp -R "$app" /Applications/
    open /Applications/SoundHop.app
    echo "Installed to /Applications"
fi
