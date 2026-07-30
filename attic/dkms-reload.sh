#!/usr/bin/env bash
# Drop PipeWire's grip on the card, swap the driver, bring PipeWire back.
# Needs root; the user services are addressed via the invoking user's session.
set -euo pipefail

RUSER="${SUDO_USER:-$USER}"
UID_="$(id -u "$RUSER")"
usvc() { sudo -u "$RUSER" XDG_RUNTIME_DIR="/run/user/$UID_" systemctl --user "$@"; }

UNITS="wireplumber pipewire-pulse.service pipewire-pulse.socket pipewire.service pipewire.socket"

echo "==> stopping audio stack"
usvc stop $UNITS || true
sleep 1

echo "==> reloading snd-usb-audio"
if ! modprobe -r snd-usb-audio; then
	echo "!! module busy. Holders:" >&2
	fuser -v /dev/snd/* 2>&1 | sed 's/^/   /' >&2
	usvc start $UNITS || true
	exit 1
fi
modprobe snd-usb-audio

echo "==> restarting audio stack"
usvc start pipewire.socket pipewire-pulse.socket
usvc start wireplumber

sleep 2
echo
echo "==> loaded from:"
modinfo -F filename snd-usb-audio
echo "==> tainted: $(cat /proc/sys/kernel/tainted)  (4096 = out-of-tree, expected)"
echo
for s in /proc/asound/card*/stream0; do
	[[ -e "$s" ]] && { echo "==> $s"; cat "$s"; }
done
