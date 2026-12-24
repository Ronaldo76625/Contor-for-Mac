#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
umask 077
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' src/Info.plist)
base="Mando-TV-$version-universal"
mkdir -p build
temp=$(mktemp -d "$PWD/build/verify.XXXXXXXX")
mkdir "$temp/volume"
unzip -q "dist/$base.zip" -d "$temp"
cmp "$temp/$base.dmg" "dist/$base.dmg"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$temp/volume" "$temp/$base.dmg"
trap 'hdiutil detach "$temp/volume"' EXIT
test "$(readlink "$temp/volume/Applications")" = /Applications
app="$temp/Installed App/Mando TV.app"
ditto "$temp/volume/Mando TV.app" "$app"
codesign --verify --deep --strict --verbose=2 "$app"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")" = "$version"
cmp web/index.html "$app/Contents/Resources/index.html"
for f in "$app/Contents/MacOS/Mando TV" "$app/Contents/Frameworks/MediaRemoteAdapter.framework/MediaRemoteAdapter"; do
  archs=$(lipo -archs "$f")
  echo "$archs"
  [[ "$archs" == *arm64* && "$archs" == *x86_64* ]]
  if otool -L "$f" | grep -E '^[[:space:]]+(/Users/|/opt/homebrew/|/usr/local/)'; then exit 1; fi
done
test -s "$app/Contents/Resources/index.html"
test -s "$app/Contents/Resources/MediaRemoteAdapter-LICENSE.txt"
test -s "$app/Contents/Resources/MandoTV.icns"
if [[ -x /usr/bin/perl ]]; then
  /usr/bin/perl "$app/Contents/Resources/mediaremote-adapter.pl" "$app/Contents/Frameworks/MediaRemoteAdapter.framework" get --no-artwork --now | wc -c
fi
echo "Verified $app"
