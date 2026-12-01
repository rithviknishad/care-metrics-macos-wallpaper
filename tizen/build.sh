#!/usr/bin/env bash
# Packages the scene as a Samsung TV (Tizen) app: build/tizen/CareLiveWallpaper.wgt
#   ./tizen/build.sh                          package only
#   ./tizen/build.sh --install <TV address>   package, then install it on the TV and open it
#
# Needs the Tizen Studio CLI and a Samsung TV certificate profile (see README.md).
# Optional environment:
#   TIZEN_STUDIO       where Tizen Studio is (default ~/tizen-studio)
#   TIZEN_STUDIO_DATA  where its data is (default ~/tizen-studio-data)
#   CERT_PROFILE       certificate profile to sign with (default: the active one in Certificate Manager)
#   VERSION            app version, e.g. 1.2.0 (default: config.xml's)
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
root="$(dirname "$here")"
studio="${TIZEN_STUDIO:-$HOME/tizen-studio}"
tizen="$studio/tools/ide/bin/tizen"
sdb="$studio/tools/sdb"
profiles="${TIZEN_STUDIO_DATA:-$HOME/tizen-studio-data}/profile/profiles.xml"
profile="${CERT_PROFILE:-$(sed -n 's/.*<profiles active="\([^"]*\)".*/\1/p' "$profiles" 2>/dev/null | head -1)}"
app_id="CareLiveWP.CareLiveWallpaper"
out="$root/build/tizen"
stage="$out/CareLiveWallpaper"
wgt="CareLiveWallpaper.wgt"

[ -x "$tizen" ] || { echo "Tizen Studio CLI not found at $studio (set TIZEN_STUDIO)" >&2; exit 1; }
[ -n "$profile" ] || { echo "No certificate profile: create one in Certificate Manager, or set CERT_PROFILE" >&2; exit 1; }

# Stage the scene with the TV files. The TV scripts load before the scene's own scripts.
rm -rf "$stage" && mkdir -p "$stage"
cp -R "$root/web/." "$stage/"
cp "$here/config.xml" "$here/tv.js" "$here/icon.png" "$stage/"
find "$stage" -name .DS_Store -delete
[ -z "${VERSION:-}" ] || sed -i '' "s/version=\"[0-9.]*\" viewmodes/version=\"$VERSION\" viewmodes/" "$stage/config.xml"
python3 -I - "$stage/index.html" <<'PY'
import sys
path = sys.argv[1]
html = open(path, encoding="utf-8").read()
anchor = '<script src="pace.js"></script>'
assert html.count(anchor) == 1, "expected exactly one pace.js script tag"
hook = '<script src="$WEBAPIS/webapis/webapis.js"></script>\n<script src="tv.js"></script>\n'
open(path, "w", encoding="utf-8").write(html.replace(anchor, hook + anchor))
PY

rm -f "$out"/*.wgt
"$tizen" package -t wgt -s "$profile" -o "$out" -- "$stage" | grep -v "^$" | tail -2
built="$(ls "$out"/*.wgt | head -1)"
[ "$built" = "$out/$wgt" ] || mv "$built" "$out/$wgt"
echo "Packaged $out/$wgt (signed with profile $profile)"

[ "${1:-}" = "--install" ] || exit 0

# The TV must be in Developer Mode with this Mac's address set as the host.
if [ -n "${2:-}" ]; then "$sdb" connect "$2" > /dev/null; fi
serial="$("$sdb" devices | awk 'NR > 1 && $2 == "device" { print $1; exit }')"
[ -n "$serial" ] || { echo "No TV connected. Run: $0 --install <TV address>" >&2; exit 1; }
"$tizen" install -s "$serial" -n "$wgt" -- "$out" | grep -v "^$" | tail -2
"$tizen" run -s "$serial" -p "$app_id" | grep -v "^$" | tail -1
