#!/usr/bin/env bash
# Build dist/synetheon-linux-x64.tar.gz: the Flutter Linux bundle with the bun backend and a
# bun runtime next to the executable (bundle/backend, bundle/bun/bun), so it runs on its own.
#
#   scripts/build_linux.sh
# Needs: flutter, bun, and the Linux desktop toolchain
#   (clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_SRC="$ROOT/app"
BACKEND="$ROOT/backend"
DIST="$ROOT/dist"
ARCH="${ARCH:-x64}"

BUN="${BUN:-$(command -v bun || true)}"
[ -z "$BUN" ] && [ -x "$HOME/.bun/bin/bun" ] && BUN="$HOME/.bun/bin/bun"
[ -z "$BUN" ] && { echo "bun not found (set BUN=/path/to/bun)" >&2; exit 1; }
echo "==> bun: $BUN ($("$BUN" --version))"

(cd "$BACKEND" && "$BUN" install --frozen-lockfile --production)

echo "==> flutter build linux --release"
(cd "$APP_SRC" && flutter build linux --release)

BUNDLE="$APP_SRC/build/linux/$ARCH/release/bundle"
OUT="$DIST/synetheon-linux-$ARCH"
rm -rf "$OUT"
mkdir -p "$DIST"
cp -a "$BUNDLE" "$OUT"

echo "==> web version (served at /app/ by the backend)"
(cd "$APP_SRC" && flutter build web --release --base-href /app/ --no-web-resources-cdn)
cp -R "$APP_SRC/build/web" "$OUT/web"

echo "==> embedding backend"
rsync -a --delete \
  --exclude '.git' --exclude '.github' --exclude 'tests' --exclude '*.bak' --exclude '.multiagents' \
  "$BACKEND/" "$OUT/backend/"
mkdir -p "$OUT/bun"
cp "$BUN" "$OUT/bun/bun"
chmod +x "$OUT/bun/bun"
cp "$APP_SRC/assets/licenses/bun-LICENSE.md" "$OUT/bun/LICENSE.md"
cp "$ROOT/LICENSE" "$ROOT/NOTICE.md" "$OUT/"

tar -C "$DIST" -czf "$DIST/synetheon-linux-$ARCH.tar.gz" "synetheon-linux-$ARCH"
du -sh "$OUT" "$DIST/synetheon-linux-$ARCH.tar.gz"
echo "==> built $DIST/synetheon-linux-$ARCH.tar.gz (run ./synetheon inside)"
