#!/usr/bin/env bash
# Builds "Care Live Wallpaper.app" into ./build (needs the Xcode Command Line Tools).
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
lipo -create "${bins[@]}" -output "$exe"
rm -f "${bins[@]}" "$build"/swiftc-*.log

cp "$here/macos/Info.plist" "$app/Contents/Info.plist"
cp -R "$here/web" "$app/Contents/Resources/web"

iconset="$build/AppIcon.iconset"
rm -rf "$iconset" && mkdir -p "$iconset"
for s in 16 32 128 256 512; do
  "$exe" --render-icon "$iconset/icon_${s}x${s}.png" "$s"
  "$exe" --render-icon "$iconset/icon_${s}x${s}@2x.png" "$((s * 2))"
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
rm -rf "$iconset"

codesign --force --sign - "$app" >/dev/null
echo "Built $app ($(lipo -archs "$exe"))"
