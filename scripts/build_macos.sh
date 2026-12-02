#!/usr/bin/env bash
# Build dist/Synetheon.app (智谕): the Flutter client with the bun backend and a bun
# runtime embedded in Contents/Resources, so the app runs on its own.
#
#   scripts/build_macos.sh            # build
#   scripts/build_macos.sh --install  # build, then copy to /Applications
#   NOTARIZE=0 scripts/build_macos.sh   # skip notarization (quick local build)
# Full release (version, tests, DMG, notarization, tag): ./release — see docs/RELEASE.md
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_SRC="$ROOT/app"
BACKEND="$ROOT/backend"
DIST="$ROOT/dist"

BUN="${BUN:-$(command -v bun || true)}"
[ -z "$BUN" ] && [ -x "$HOME/.bun/bin/bun" ] && BUN="$HOME/.bun/bin/bun"
[ -z "$BUN" ] && { echo "bun not found (set BUN=/path/to/bun)" >&2; exit 1; }
echo "==> bun: $BUN ($("$BUN" --version))"

if [ ! -d "$BACKEND/node_modules" ]; then
  echo "==> installing backend dependencies"
  (cd "$BACKEND" && "$BUN" install --frozen-lockfile)
fi

echo "==> flutter build macos --release"
(cd "$APP_SRC" && flutter build macos --release)

BUILT="$APP_SRC/build/macos/Build/Products/Release/Synetheon.app"
rm -rf "$DIST/Synetheon.app"
mkdir -p "$DIST"
cp -R "$BUILT" "$DIST/"
# Leave no second Synetheon.app behind for Launchpad/Spotlight: drop the Flutter build copy
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$LSREGISTER" -u "$BUILT" >/dev/null 2>&1 || true
rm -rf "$BUILT"
RES="$DIST/Synetheon.app/Contents/Resources"

# Chinese systems show the app as "智谕" (Finder, Dock, Launchpad)
mkdir -p "$RES/zh-Hans.lproj" "$RES/en.lproj"
cp "$APP_SRC/macos/Runner/zh-Hans.lproj/InfoPlist.strings" "$RES/zh-Hans.lproj/"
printf '"CFBundleDisplayName" = "Synetheon";\n"CFBundleName" = "Synetheon";\n' > "$RES/en.lproj/InfoPlist.strings"
/usr/libexec/PlistBuddy -c "Delete :LSHasLocalizedDisplayName" "$DIST/Synetheon.app/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :LSHasLocalizedDisplayName bool true" "$DIST/Synetheon.app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Delete :CFBundleLocalizations" "$DIST/Synetheon.app/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :CFBundleLocalizations array" -c "Add :CFBundleLocalizations:0 string en" -c "Add :CFBundleLocalizations:1 string zh-Hans" "$DIST/Synetheon.app/Contents/Info.plist"

echo "==> web version (watch from a browser: served at /app/ by the backend)"
(cd "$APP_SRC" && flutter build web --release --base-href /app/ --no-web-resources-cdn >/dev/null)
rm -rf "$RES/web"
cp -R "$APP_SRC/build/web" "$RES/web"

echo "==> embedding backend"
rsync -a --delete \
  --exclude '.git' --exclude '.github' --exclude 'tests' --exclude '*.bak' --exclude '.multiagents' \
  "$BACKEND/" "$RES/backend/"
mkdir -p "$RES/bun"
install_universal_bun() {
  local target="$1"
  local archs
  archs="$(lipo -archs "$BUN" 2>/dev/null || true)"
  if [ "${UNIVERSAL:-1}" = "0" ] || (echo "$archs" | grep -qw arm64 && echo "$archs" | grep -qw x86_64); then
    cp "$BUN" "$target"
    return 0
  fi

  local ver cache_dir arm64_bin x64_bin
  ver="$("$BUN" --version)"
  cache_dir="${BUN_CACHE_DIR:-/tmp/synetheon-bun-cache}/v${ver}"
  mkdir -p "$cache_dir"

  fetch_bun_slice() {
    local dst="$1"; shift
    if [ -x "$dst" ]; then return 0; fi
    local asset url tmpzip tmpdir
    for asset in "$@"; do
      url="https://github.com/oven-sh/bun/releases/download/bun-v${ver}/${asset}.zip"
      tmpzip="$cache_dir/${asset}.zip"
      tmpdir="$cache_dir/${asset}.tmp"
      echo "==> downloading $url"
      rm -rf "$tmpzip" "$tmpdir"
      if curl -fsSL --retry 3 --retry-delay 3 "$url" -o "$tmpzip"; then
        unzip -qo "$tmpzip" -d "$tmpdir"
        local found
        found="$(find "$tmpdir" -type f -name bun | head -1)"
        if [ -n "$found" ]; then
          chmod +x "$found"
          mv "$found" "$dst"
          rm -rf "$tmpzip" "$tmpdir"
          return 0
        fi
      fi
      rm -rf "$tmpzip" "$tmpdir"
    done
    return 1
  }

  if echo "$archs" | grep -qw arm64; then
    arm64_bin="$BUN"
    x64_bin="${BUN_X64:-$cache_dir/bun-x64}"
    # Use baseline x64 so older Intel Macs without AVX2 (still on macOS 12+) work too
    fetch_bun_slice "$x64_bin" "bun-darwin-x64-baseline" "bun-darwin-x64" \
      || { echo "!! failed to download bun v${ver} for macOS x64 (set BUN_X64=/path/to/x64/bun or UNIVERSAL=0)" >&2; exit 1; }
  elif echo "$archs" | grep -qw x86_64; then
    x64_bin="$BUN"
    arm64_bin="${BUN_ARM64:-$cache_dir/bun-arm64}"
    fetch_bun_slice "$arm64_bin" "bun-darwin-aarch64" \
      || { echo "!! failed to download bun v${ver} for macOS arm64 (set BUN_ARM64=/path/to/arm64/bun or UNIVERSAL=0)" >&2; exit 1; }
  else
    echo "!! unexpected bun archs: $archs" >&2
    exit 1
  fi

  echo "==> creating universal bun (arm64 + x86_64)"
  lipo -create "$arm64_bin" "$x64_bin" -output "$target"
  local out_archs
  out_archs="$(lipo -archs "$target")"
  echo "    universal bun archs: $out_archs"
  if ! (echo "$out_archs" | grep -qw arm64 && echo "$out_archs" | grep -qw x86_64); then
    echo "!! universal bun verification failed: $out_archs" >&2
    exit 1
  fi
}
install_universal_bun "$RES/bun/bun"
cp "$APP_SRC/assets/licenses/bun-LICENSE.md" "$RES/bun/LICENSE.md"
chmod +x "$RES/bun/bun"

# Developer ID when one is installed (or SIGN_IDENTITY="…"), otherwise ad hoc
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1)}"
APP="$DIST/Synetheon.app"
if [ -n "$IDENTITY" ]; then
  echo "==> signing with: $IDENTITY"
  SIGN=(codesign --force --timestamp --options runtime --sign "$IDENTITY")
else
  echo "==> no Developer ID found — signing ad hoc"
  SIGN=(codesign --force --sign -)
fi
# Inside out: bun (JIT entitlements), native modules, frameworks, then the app
"${SIGN[@]}" --entitlements "$APP_SRC/macos/Runner/Bun.entitlements" "$RES/bun/bun"
find "$RES/backend" -type f \( -name "*.node" -o -name "*.dylib" \) -print0 | xargs -0 -I{} "${SIGN[@]}" {}
for fw in "$APP/Contents/Frameworks/"*.framework "$APP/Contents/Frameworks/"*.dylib; do
  [ -e "$fw" ] && "${SIGN[@]}" "$fw"
done
"${SIGN[@]}" --entitlements "$APP_SRC/macos/Runner/Release.entitlements" "$APP"
codesign --verify --deep --strict "$APP" && echo "    signature ok"
spctl --assess --type execute -v "$APP" 2>&1 | sed 's/^/    gatekeeper: /' || true

# Notarization, same credentials as the company's other apps (pncs_app tool/release_sop.py):
# the keychain profile NOTARY_PROFILE (default punovia-notary); if it is gone, an App Store
# Connect API key (ASC_KEY_ID / ASC_ISSUER_ID / ASC_PRIVATE_KEY_PATH, or Blitz's
# ~/.blitz/asc-agent/config.json), which is also stored back as the profile.
# NOTARIZE=0 skips it (e.g. quick local builds).
NOTARY_PROFILE="${NOTARY_PROFILE:-punovia-notary}"
notary_auth() {
  if xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
    NOTARY_ARGS=(--keychain-profile "$NOTARY_PROFILE"); return 0
  fi
  local cfg="$HOME/.blitz/asc-agent/config.json"
  local kid="${ASC_KEY_ID:-}" iss="${ASC_ISSUER_ID:-}" key="${ASC_PRIVATE_KEY_PATH:-}"
  if [ -f "$cfg" ]; then
    [ -n "$kid" ] || kid="$(/usr/bin/python3 -c 'import json,sys;print(json.load(open(sys.argv[1])).get("key_id",""))' "$cfg")"
    [ -n "$iss" ] || iss="$(/usr/bin/python3 -c 'import json,sys;print(json.load(open(sys.argv[1])).get("issuer_id",""))' "$cfg")"
    [ -n "$key" ] || key="$(/usr/bin/python3 -c 'import json,sys;print(json.load(open(sys.argv[1])).get("private_key_path",""))' "$cfg")"
  fi
  if [ -z "$kid" ] || [ -z "$iss" ] || [ ! -f "$key" ]; then return 1; fi
  echo "    keychain profile $NOTARY_PROFILE unavailable — using the App Store Connect API key"
  xcrun notarytool store-credentials "$NOTARY_PROFILE" --key "$key" --key-id "$kid" --issuer "$iss" --validate >/dev/null 2>&1 || true
  NOTARY_ARGS=(--key "$key" --key-id "$kid" --issuer "$iss")
}
# A fresh ticket can take a while to reach Apple's CDN (stapler error 68): retry.
staple_retry() {
  local i
  for i in 1 2 3 4 5 6 7 8; do
    xcrun stapler staple "$1" && return 0
    echo "    staple not ready (attempt $i), retrying in 45 s"; sleep 45
  done
  return 1
}

if [ "${NOTARIZE:-1}" != "0" ] && [ -n "$IDENTITY" ]; then
  if notary_auth; then
    echo "==> notarizing (${NOTARY_ARGS[0]} …)"
    ditto -c -k --keepParent "$APP" "$DIST/Synetheon.zip"
    # Submit, then wait separately: a dropped connection while waiting reconnects instead of failing
    sub=""
    for _ in 1 2 3; do
      sub="$(xcrun notarytool submit "$DIST/Synetheon.zip" "${NOTARY_ARGS[@]}" 2>&1 | sed -n 's/^ *id: //p' | head -1)"
      [ -n "$sub" ] && break; echo "    submit failed, retrying in 20 s"; sleep 20
    done
    rm -f "$DIST/Synetheon.zip"
    [ -z "$sub" ] && { echo "!! could not submit for notarization" >&2; exit 1; }
    echo "    submitted $sub"
    status="In Progress"
    for _ in $(seq 1 12); do   # up to ~3 h of 15-minute waits
      xcrun notarytool wait "$sub" "${NOTARY_ARGS[@]}" --timeout 15m >/dev/null 2>&1 || true
      status="$(xcrun notarytool info "$sub" "${NOTARY_ARGS[@]}" 2>/dev/null | sed -n 's/^ *status: //p' | head -1)"
      [ "$status" != "In Progress" ] && [ -n "$status" ] && break
      echo "    still in progress…"
    done
    echo "    status: $status"
    if [ "$status" != "Accepted" ]; then
      xcrun notarytool log "$sub" "${NOTARY_ARGS[@]}" || true
      echo "!! notarization was not accepted" >&2; exit 1
    fi
    staple_retry "$APP"
    xcrun stapler validate "$APP"
    spctl --assess --type execute -v "$APP" 2>&1 | sed 's/^/    gatekeeper: /' || true
  else
    echo "==> no notarization credentials (profile $NOTARY_PROFILE or App Store Connect API key) — skipped"
  fi
fi

du -sh "$DIST/Synetheon.app"
echo "==> built $DIST/Synetheon.app"

if [ "${1:-}" = "--install" ]; then
  rm -rf /Applications/Synetheon.app
  rm -rf /Applications/Troika.app   # the app's earlier name
  ditto "$DIST/Synetheon.app" /Applications/Synetheon.app
  "$LSREGISTER" -u "$DIST/Synetheon.app" >/dev/null 2>&1 || true
  rm -rf "$DIST/Synetheon.app"   # installed copy is the only one left
  echo "==> installed /Applications/Synetheon.app"
fi
