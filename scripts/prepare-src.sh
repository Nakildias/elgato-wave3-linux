#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0
# Copyright (C) 2026 Nakildias <nakildiaspro@gmail.com>
# Stage a standalone, patched copy of sound/usb/ that builds out of tree.
#
#   ./scripts/prepare-src.sh [kernel-release]
#
# Defaults to the running kernel. Produces ./src/ ready for
#   make -C /usr/lib/modules/<rel>/build M=$PWD/src modules
set -euo pipefail

KREL="${1:-$(uname -r)}"
KVER="${KREL%%-*}"                       # 7.1.5-arch1-1 -> 7.1.5
KMAJ="${KVER%%.*}"                       # -> 7
[[ "$KVER" == *.*.0 ]] && KVER="${KVER%.0}"   # kernel.org ships x.y, not x.y.0

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILDDIR="$ROOT/.build"
SRC="$ROOT/src"
KBUILD="/usr/lib/modules/$KREL/build"
TARBALL="linux-$KVER.tar.xz"
URL="https://cdn.kernel.org/pub/linux/kernel/v${KMAJ}.x/$TARBALL"

echo "==> target kernel $KREL (upstream $KVER)"

if [[ ! -d "$KBUILD" ]]; then
	echo "!! $KBUILD is missing. Install the headers first:" >&2
	echo "     sudo pacman -S --needed linux-headers dkms" >&2
	exit 1
fi

mkdir -p "$BUILDDIR"
if [[ ! -f "$BUILDDIR/$TARBALL" ]]; then
	echo "==> downloading $URL"
	curl -fL --progress-bar -o "$BUILDDIR/$TARBALL.part" "$URL"
	mv "$BUILDDIR/$TARBALL.part" "$BUILDDIR/$TARBALL"
fi

echo "==> extracting sound/usb"
rm -rf "$SRC"
mkdir -p "$SRC"
# Top level of sound/usb only: the subdirectories are separate modules.
tar -xJf "$BUILDDIR/$TARBALL" -C "$SRC" --strip-components=3 \
	--wildcards --no-wildcards-match-slash \
	"linux-$KVER/sound/usb/*.c" \
	"linux-$KVER/sound/usb/*.h" \
	"linux-$KVER/sound/usb/Makefile"

# Drop the "descend into subdirectory" rules; those build unrelated modules
# (line6, caiaq, 6fire, usx2y, qcom, ...) that we did not extract.
sed -i -E '/\+=.*\/[[:space:]]*$/d' "$SRC/Makefile"

echo "==> applying Wave:3 quirk"
python3 "$ROOT/scripts/apply-wave3.py" "$SRC"

echo "==> ready: $SRC"
echo "    build with: make -C $KBUILD M=$SRC modules"
