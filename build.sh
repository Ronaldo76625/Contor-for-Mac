#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
umask 022
app="build/Mando TV.app"
contents="$app/Contents"
framework="$contents/Frameworks/MediaRemoteAdapter.framework"
current="$framework/Versions/A"
res="$contents/Resources"
vendor=vendor/mediaremote-adapter
flags=(-arch arm64 -arch x86_64 -mmacosx-version-min=11.0 -O2 -fobjc-arc -fblocks)
identity="${DEVELOPER_ID:--}"
sign=(--force --options runtime --sign "$identity")
if [[ "$identity" != '-' ]]; then sign+=(--timestamp); fi
mkdir -p build
if [[ -d "$app" ]]; then mv "$app" "build/prev-$(uuidgen).app"; fi
mkdir -p "$current/Resources" "$contents/MacOS" "$res"
ln -s A "$framework/Versions/Current"
ln -s Versions/Current/MediaRemoteAdapter "$framework/MediaRemoteAdapter"
ln -s Versions/Current/Resources "$framework/Resources"
cp tools/Framework.plist "$current/Resources/Info.plist"
cp "$vendor/LICENSE" "$res/MediaRemoteAdapter-LICENSE.txt"
cp "$vendor/bin/mediaremote-adapter.pl" "$res/"
chmod 644 "$res/mediaremote-adapter.pl"
clang $flags -dynamiclib -install_name @rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter \
  -I"$vendor/include" -I"$vendor/src" "$vendor"/src/{adapter,private,utility}/*.m \
  -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
  -o "$current/MediaRemoteAdapter"
codesign $sign "$framework"
cp src/Info.plist "$contents/"
cp web/index.html "$res/"
clang -O2 -fobjc-arc -framework AppKit tools/Design.m -o build/design
build/design
iconutil -c icns build/MandoTV.iconset -o "$res/MandoTV.icns"
clang $flags -Wall -Wextra -Wno-unused-parameter -framework Cocoa -framework CoreImage \
  -framework ApplicationServices -framework CoreAudio -framework SystemConfiguration \
  src/*.m -o "$contents/MacOS/Mando TV"
codesign $sign "$app"
codesign --verify --deep --strict "$app"
for file in "$contents/MacOS/Mando TV" "$current/MediaRemoteAdapter"; do
  archs=$(lipo -archs "$file")
  [[ "$archs" == *arm64* && "$archs" == *x86_64* ]] || exit 1
done
