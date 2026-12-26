#!/bin/bash
# Stage a release disk image after notarizing and stapling the app.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${SIGN_IDENTITY:?Set SIGN_IDENTITY to a Developer ID Application identity}"
app=dist/SharePath.app
codesign --verify --strict --deep "$app"
codesign --verify --strict dist/sharepath
xcrun stapler validate "$app"
version="$(dist/sharepath --version)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ "$version" == "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")" ]]

work="$(mktemp -d "$PWD/dist/.dmg.XXXXXX")"
trap 'rm -rf "$work"' EXIT
root="$work/payload"
image="SharePath-$version-macos.dmg"
mkdir -p "$root/CLI" "$root/Documentation/Docs/Images"
ditto --noextattr --norsrc "$app" "$root/SharePath.app"
ln -s /Applications "$root/Applications"
cp dist/sharepath "$root/CLI/"
cp LICENSE README.md CONTRIBUTING.md SECURITY.md "$root/Documentation/"
cp Docs/Release.md "$root/Documentation/Docs/"
cp Docs/Images/{icon,traffic,moved,preview}.png "$root/Documentation/Docs/Images/"
hdiutil create -quiet -volname SharePath -srcfolder "$root" -fs HFS+ -format UDZO "$work/$image"
codesign --sign "$SIGN_IDENTITY" --timestamp --identifier org.sharepath.diskimage "$work/$image"
codesign --verify --strict "$work/$image"
mv -n "$work/$image" dist/
if [[ -e "$work/$image" ]]; then
  echo "Already exists: dist/$image" >&2
  exit 1
fi
echo "Signed dist/$image. Notarize and staple the disk image before release."
