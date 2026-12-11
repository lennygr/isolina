#!/usr/bin/env bash
# Builds an installable (unsigned for distribution) .ipa from an archive made
# with CODE_SIGNING_ALLOWED=NO. Binaries get an ad-hoc signature carrying the
# entitlements, so re-signing tools (Sideloadly...) see the App Group.
#   Tools/ci/package_ipa.sh build/Isolina.xcarchive build/Isolina.ipa
set -euo pipefail
ARCHIVE="$1"
OUT="$2"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APP="$ARCHIVE/Products/Applications/Isolina.app"
[ -d "$APP" ] || { echo "missing $APP"; exit 1; }
WORK="$(mktemp -d)"
mkdir -p "$WORK/Payload"
cp -R "$APP" "$WORK/Payload/"
APPDIR="$WORK/Payload/Isolina.app"

if [ -d "$APPDIR/Frameworks" ]; then
  find "$APPDIR/Frameworks" -maxdepth 1 \( -name "*.framework" -o -name "*.dylib" \) -print0 |
    xargs -0 -I{} codesign --force --sign - --timestamp=none "{}"
fi
APPEX="$APPDIR/PlugIns/IsolinaWidgets.appex"
[ -d "$APPEX" ] || { echo "missing widget extension"; exit 1; }
codesign --force --sign - --timestamp=none --entitlements "$ROOT/Config/IsolinaWidgets.entitlements" "$APPEX"
codesign --force --sign - --timestamp=none --entitlements "$ROOT/Config/Isolina.entitlements" "$APPDIR"
codesign -d --entitlements - "$APPDIR" 2>&1 | head -20 || true

for f in IsolinaPulse2.ttf IsolinaPulse5.ttf IsolinaPulse10.ttf isolina-plin.wav; do
  [ -f "$APPDIR/$f" ] || { echo "missing $f in app bundle"; exit 1; }
done
for f in IsolinaPulse2.ttf IsolinaPulse5.ttf IsolinaPulse10.ttf; do
  [ -f "$APPEX/$f" ] || { echo "missing $f in widget bundle"; exit 1; }
done

mkdir -p "$(dirname "$OUT")"
OUT_ABS="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
rm -f "$OUT_ABS"
(cd "$WORK" && zip -qry "$OUT_ABS" Payload)
rm -rf "$WORK"
ls -la "$OUT_ABS"
unzip -l "$OUT_ABS" | tail -n 40
