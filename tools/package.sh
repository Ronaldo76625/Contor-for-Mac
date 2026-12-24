#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
umask 022
mkdir -p dist
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "build/Mando TV.app/Contents/Info.plist")
file="Mando-TV-$version-universal"
app="build/Mando TV.app"
codesign --verify --deep --strict "$app"
builder=${DMGBUILD:-build/packaging/bin/dmgbuild}
for suffix in dmg zip; do
  if [[ -f "dist/$file.$suffix" ]]; then mv "dist/$file.$suffix" "build/old-$(uuidgen).$suffix"; fi
done
"$builder" -s tools/dmg.py 'Mando TV' "dist/$file.dmg"
if [[ -n "${DEVELOPER_ID:-}" ]]; then
  codesign --sign "$DEVELOPER_ID" --timestamp "dist/$file.dmg"
  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit "dist/$file.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "dist/$file.dmg"
    xcrun stapler validate "dist/$file.dmg"
  fi
fi
cd dist
hdiutil verify "$file.dmg"
zip -q -X -0 "$file.zip" "$file.dmg"
unzip -t "$file.zip"
shasum -a 256 "$file.dmg" "$file.zip" > SHA256SUMS
