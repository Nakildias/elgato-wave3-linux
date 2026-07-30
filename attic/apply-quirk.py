#!/usr/bin/env python3
"""Insert the Elgato Wave:3 quirk into a copy of sound/usb/.

Anchored insertion rather than a unified diff, so it keeps applying across
kernel releases where the surrounding lines drift.

Usage: apply-quirk.py <path-to-sound/usb-copy> [<path-to-quirk-snippets>]
"""

import re
import sys
from pathlib import Path

VID_PID = "0x0fd9, 0x0070"


def die(msg):
    sys.exit("apply-quirk: error: " + msg)


def check_flags(usbaudio_h, snippet):
    """Every QUIRK_FLAG_* we reference must exist in this tree."""
    known = set(re.findall(r"#define\s+(QUIRK_FLAG_[A-Z0-9_]+)",
                           usbaudio_h.read_text()))
    if not known:
        die(f"no QUIRK_FLAG_* definitions found in {usbaudio_h}")
    # Strip comments first: flags merely discussed in the rationale are not
    # flags we are setting, and reporting them would misrepresent the entry.
    code = re.sub(r"/\*.*?\*/", "", snippet, flags=re.S)
    used = set(re.findall(r"QUIRK_FLAG_[A-Z0-9_]+", code))
    missing = sorted(used - known)
    if missing:
        die("this kernel does not define: " + ", ".join(missing) +
            "\n  available flags:\n    " + "\n    ".join(sorted(known)) +
            "\n  Drop the unsupported names from quirk/quirks.c.snippet and "
            "re-run.")
    print(f"  flags verified against {usbaudio_h.name}: "
          f"{', '.join(sorted(used))}")


def insert_before(path, lines, predicate, snippet, what):
    for i, line in enumerate(lines):
        if predicate(i, line):
            lines[i:i] = snippet.splitlines(keepends=True)
            path.write_text("".join(lines))
            print(f"  {path.name}: inserted {what} at line {i + 1}")
            return
    die(f"anchor for {what} not found in {path}")


def patch_quirks_table(path, snippet):
    lines = path.read_text().splitlines(keepends=True)
    insert_before(
        path, lines,
        lambda i, l: l.startswith("#undef USB_DEVICE_VENDOR_SPEC"),
        snippet, "device entry")


def patch_quirks_c(path, snippet):
    lines = path.read_text().splitlines(keepends=True)
    start = next((i for i, l in enumerate(lines)
                  if "quirk_flags_table[]" in l), None)
    if start is None:
        die(f"quirk_flags_table[] not found in {path}")
    term = re.compile(r"^\s*\{\}\s*/\*\s*terminator\s*\*/")
    insert_before(
        path, lines,
        lambda i, l: i > start and term.match(l),
        snippet, "quirk flags")


def main():
    src = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else None
    if not src or not src.is_dir():
        sys.exit(__doc__)
    quirkdir = (Path(sys.argv[2]) if len(sys.argv) > 2
                else Path(__file__).resolve().parent.parent / "quirk")

    table_h, quirks_c = src / "quirks-table.h", src / "quirks.c"
    usbaudio_h = src / "usbaudio.h"
    for f in (table_h, quirks_c, usbaudio_h):
        if not f.is_file():
            die(f"{f} missing -- is {src} really a copy of sound/usb?")

    if VID_PID in table_h.read_text() or VID_PID in quirks_c.read_text():
        print("  already patched, nothing to do")
        return

    table_snip = (quirkdir / "quirks-table.h.snippet").read_text()
    flags_snip = (quirkdir / "quirks.c.snippet").read_text()

    check_flags(usbaudio_h, flags_snip)
    patch_quirks_table(table_h, table_snip)
    patch_quirks_c(quirks_c, flags_snip)


if __name__ == "__main__":
    main()
