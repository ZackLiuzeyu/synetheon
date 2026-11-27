#!/usr/bin/env bash
# Build dist/Troika.app (AI听证会): the Flutter client with the bun backend and a bun
# runtime embedded in Contents/Resources, so the app runs on its own.
#
#   scripts/build_macos.sh            # build
#   scripts/build_macos.sh --install  # build, then copy to /Applications
#   NOTARY_PROFILE=notary scripts/build_macos.sh   # also notarize (xcrun notarytool store-credentials notary …)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_SRC="$ROOT/app"
BACKEND="$ROOT/backend"
DIST="$ROOT/dist"

BUN="${BUN:-$(command -v bun || true)}"
[ -z "$BUN" ] && [ -x "$HOME/.bun/bin/bun" ] && BUN="$HOME/.bun/bin/bun"
[ -z "$BUN" ] && [ -x "$HOME/.local/share/multiagents/bin/bun" ] && BUN="$HOME/.local/share/multiagents/bin/bun"
[ -z "$BUN" ] && { echo "bun not found (set BUN=/path/to/bun)" >&2; exit 1; }
echo "==> bun: $BUN ($("$BUN" --version))"

if [ ! -d "$BACKEND/node_modules" ]; then
  echo "==> installing backend dependencies"
  (cd "$BACKEND" && "$BUN" install --frozen-lockfile)
fi

echo "==> flutter build macos --release"
(cd "$APP_SRC" && flutter build macos --release)

BUILT="$APP_SRC/build/macos/Build/Products/Release/Troika.app"
rm -rf "$DIST/Troika.app"
mkdir -p "$DIST"
cp -R "$BUILT" "$DIST/"
RES="$DIST/Troika.app/Contents/Resources"

# Chinese systems show the app as "AI听证会" (Finder, Dock, Launchpad)
mkdir -p "$RES/zh-Hans.lproj" "$RES/en.lproj"
cp "$APP_SRC/macos/Runner/zh-Hans.lproj/InfoPlist.strings" "$RES/zh-Hans.lproj/"
printf '"CFBundleDisplayName" = "Troika";\n"CFBundleName" = "Troika";\n' > "$RES/en.lproj/InfoPlist.strings"
/usr/libexec/PlistBuddy -c "Delete :LSHasLocalizedDisplayName" "$DIST/Troika.app/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :LSHasLocalizedDisplayName bool true" "$DIST/Troika.app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Delete :CFBundleLocalizations" "$DIST/Troika.app/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :CFBundleLocalizations array" -c "Add :CFBundleLocalizations:0 string en" -c "Add :CFBundleLocalizations:1 string zh-Hans" "$DIST/Troika.app/Contents/Info.plist"

echo "==> embedding backend"
rsync -a --delete \
  --exclude '.git' --exclude '.github' --exclude 'tests' --exclude '*.bak' --exclude '.multiagents' \
  "$BACKEND/" "$RES/backend/"
mkdir -p "$RES/bun"
cp "$BUN" "$RES/bun/bun"
cp "$APP_SRC/assets/licenses/bun-LICENSE.md" "$RES/bun/LICENSE.md"
chmod +x "$RES/bun/bun"

# Developer ID when one is installed (or SIGN_IDENTITY="…"), otherwise ad hoc
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1)}"
APP="$DIST/Troika.app"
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

if [ -n "${NOTARY_PROFILE:-}" ] && [ -n "$IDENTITY" ]; then
  echo "==> notarizing (profile $NOTARY_PROFILE)"
  ditto -c -k --keepParent "$APP" "$DIST/Troika.zip"
  xcrun notarytool submit "$DIST/Troika.zip" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm -f "$DIST/Troika.zip"
fi

du -sh "$DIST/Troika.app"
echo "==> built $DIST/Troika.app"

if [ "${1:-}" = "--install" ]; then
  rm -rf /Applications/Troika.app
  cp -R "$DIST/Troika.app" /Applications/
  echo "==> installed /Applications/Troika.app"
fi
