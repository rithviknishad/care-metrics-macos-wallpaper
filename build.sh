#!/usr/bin/env bash
# Builds "Care Live Wallpaper.app" into ./build (needs the Xcode Command Line Tools).
#
# Optional environment:
#   VERSION            version shown in Finder and About, e.g. 1.2.0 (default: Info.plist's)
#   BUILD_NUMBER       CFBundleVersion, e.g. the CI run number (default: Info.plist's)
#   SIGN_IDENTITY      codesign identity, e.g. "Developer ID Application: …" (default: - for ad-hoc).
#                      A real identity also turns on the hardened runtime and a secure timestamp,
#                      which notarization needs.
#   REQUIRE_UNIVERSAL  set to 1 to fail instead of falling back to a native-only binary (releases)
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
build="$here/build"
app="$build/Care Live Wallpaper.app"
exe="$app/Contents/MacOS/CareLiveWallpaper"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

# Universal binary when the x86_64 SDK slice is available, native-only otherwise.
bins=()
for arch in arm64 x86_64; do
  out="$build/CareLiveWallpaper-$arch"
  if swiftc -O -swift-version 5 -target "$arch-apple-macos14.0" "$here/macos/main.swift" -o "$out" 2>"$build/swiftc-$arch.log"; then
    bins+=("$out")
  else
    echo "warning: $arch build failed (see build/swiftc-$arch.log)" >&2
  fi
done
[ ${#bins[@]} -gt 0 ] || { cat "$build"/swiftc-*.log >&2; exit 1; }
if [ "${REQUIRE_UNIVERSAL:-}" = 1 ] && [ ${#bins[@]} -lt 2 ]; then
  cat "$build"/swiftc-*.log >&2
  echo "error: a universal (arm64 + x86_64) build is required" >&2
  exit 1
fi
lipo -create "${bins[@]}" -output "$exe"
rm -f "${bins[@]}" "$build"/swiftc-*.log

cp "$here/macos/Info.plist" "$app/Contents/Info.plist"
[ -z "${VERSION:-}" ] || plutil -replace CFBundleShortVersionString -string "$VERSION" "$app/Contents/Info.plist"
[ -z "${BUILD_NUMBER:-}" ] || plutil -replace CFBundleVersion -string "$BUILD_NUMBER" "$app/Contents/Info.plist"
cp -R "$here/web" "$app/Contents/Resources/web"

iconset="$build/AppIcon.iconset"
rm -rf "$iconset" && mkdir -p "$iconset"
for s in 16 32 128 256 512; do
  "$exe" --render-icon "$iconset/icon_${s}x${s}.png" "$s"
  "$exe" --render-icon "$iconset/icon_${s}x${s}@2x.png" "$((s * 2))"
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
rm -rf "$iconset"

identity="${SIGN_IDENTITY:--}"
if [ "$identity" = "-" ]; then
  codesign --force --sign - "$app" >/dev/null
else
  codesign --force --options runtime --timestamp --sign "$identity" "$app"
fi
codesign --verify --strict "$app"
echo "Built $app ($(lipo -archs "$exe"), version $(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist"))"
