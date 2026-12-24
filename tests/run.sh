#!/bin/zsh
set -eu
cd "${0:A:h:h}"
umask 077
testapp="build/Pruebas.app"
mkdir -p "$testapp/Contents/MacOS" "$testapp/Contents/Resources"
cp web/index.html "$testapp/Contents/Resources"
exe="$testapp/Contents/MacOS/Pruebas"
clang -DMT_TEST -fobjc-arc -arch arm64 -arch x86_64 -mmacosx-version-min=11.0 -fblocks -framework Cocoa -framework CoreImage -framework ApplicationServices -framework CoreAudio -framework SystemConfiguration tests/Native.m src/*.m -o "$exe"
"$exe"
if [[ "$(uname -m)" == arm64 ]] && arch -x86_64 /usr/bin/true 2>/dev/null; then arch -x86_64 "$exe"; fi
if [[ "${1:-}" != "--ui" ]]; then exit 0; fi
sandbox=$(mktemp -d "$PWD/build/test.XXXXXX")
export TEST_SESSION="$sandbox/session"
"$exe" "$TEST_SESSION" &
server=$!
trap 'kill -TERM "$server" 2>/dev/null || true' EXIT
for i in {1..60}; do [[ -s "$TEST_SESSION" ]] && break; sleep 0.1; done
node tests/ui.cjs
