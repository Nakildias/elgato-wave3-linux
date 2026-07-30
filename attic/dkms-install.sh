#!/usr/bin/env bash
# Register the patched sound/usb snapshot with DKMS and install it.
# Run scripts/prepare-src.sh first. Needs root.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/src"
NAME="snd-usb-audio-wave3"
VER="1.0"
KREL="${1:-$(uname -r)}"
DEST="/usr/src/$NAME-$VER"

[[ -d "$SRC" ]] || { echo "!! run scripts/prepare-src.sh first" >&2; exit 1; }
[[ $EUID -eq 0 ]] || { echo "!! run as root" >&2; exit 1; }

echo "==> staging $DEST"
dkms remove -m "$NAME" -v "$VER" --all 2>/dev/null || true
rm -rf "$DEST"
mkdir -p "$DEST"
cp -a "$SRC"/. "$DEST"/
cp -a "$ROOT/dkms/dkms.conf" "$DEST"/

echo "==> dkms add / build / install for $KREL"
dkms add     -m "$NAME" -v "$VER"
dkms build   -m "$NAME" -v "$VER" -k "$KREL"
dkms install -m "$NAME" -v "$VER" -k "$KREL" --force

echo
dkms status -m "$NAME"
echo "==> installed. Reload with: dkms/reload.sh"
