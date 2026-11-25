#!/bin/sh
# Run on macOS only. Compilation/copy does not replace signing or validation.
set -eu
if [ "$(uname -s)" != Darwin ]; then echo 'macOS host required' >&2; exit 1; fi
cd "$(dirname "$0")/.."
: "${FLUTTER_ROOT:?Set FLUTTER_ROOT to the fixed Flutter SDK}"
app="${1:-build/macos/Build/Products/Release/Fly.app}"
if [ ! -d "$app/Contents" ]; then echo 'Build the desktop app first' >&2; exit 1; fi
"$FLUTTER_ROOT/bin/cache/dart-sdk/bin/dart" build cli --target bin/fly_service.dart --output build/fly_service_macos
target="$app/Contents/Helpers/fly_service"
mkdir -p "$target/bin" "$target/lib"
cp -R build/fly_service_macos/bundle/bin/. "$target/bin/"
cp -R build/fly_service_macos/bundle/lib/. "$target/lib/"
echo 'Helper copied. Review licenses, sign nested executables/libraries and app, then validate Keychain and lifecycle on macOS.'
