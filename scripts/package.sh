#!/bin/bash
# Stage a universal app and CLI. Never installs, notarizes or publishes.
set -euo pipefail
cd "$(dirname "$0")/.."
identity="${SIGN_IDENTITY:--}"
args=(-c release --arch arm64 --arch x86_64)
swift build "${args[@]}"
bin="$(swift build "${args[@]}" --show-bin-path)"
version="$("$bin/sharepath" --version)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
mkdir -p dist
work="$(mktemp -d "$PWD/dist/.stage.XXXXXX")"
trap 'rm -rf "$work"' EXIT
app="$work/SharePath.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/Icon.iconset"
swift scripts/Icon.swift "$work/Icon.iconset"
iconutil -c icns "$work/Icon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
cp "$bin/SharePathMenu" "$app/Contents/MacOS/"
cp "$bin/sharepath" "$work/sharepath"
for executable in "$app/Contents/MacOS/SharePathMenu" "$work/sharepath"; do
  arches=" $(lipo -archs "$executable") "
  [[ "$arches" == *" arm64 "* && "$arches" == *" x86_64 "* ]]
  strip -x "$executable"
done
cat >"$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>SharePath</string>
  <key>CFBundleIdentifier</key><string>org.sharepath.menu</string>
  <key>CFBundleExecutable</key><string>SharePathMenu</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
for artifact in "$work/sharepath" "$app"; do
  codesign --force --options runtime --sign "$identity" "$artifact"
  codesign --verify --strict --deep "$artifact"
done
"$work/sharepath" --demo --json | /usr/bin/python3 -m json.tool >/dev/null
for name in SharePath.app sharepath; do
  rm -rf "dist/$name"
  mv "$work/$name" dist/
done
cp LICENSE dist/
cp README.md dist/
mkdir -p dist/Docs
cp Docs/{SharePath.png,Release.md} dist/Docs/
archive="SharePath-$version-macos.zip"
(cd dist && rm -f "$archive" && /usr/bin/zip -qr "$archive" SharePath.app sharepath LICENSE README.md Docs/SharePath.png Docs/Release.md && shasum -a 256 "$archive")
echo "Local candidate only. Not notarized or published."
