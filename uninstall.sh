#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0
# Copyright (C) 2026 Nakildias <nakildiaspro@gmail.com>
# Elgato Wave:3 -- remove everything install.sh added.
# https://github.com/Nakildias/elgato-wave3-linux
#
#   sudo ./uninstall.sh
#
# Removes the DKMS module and the two config files, then reloads the audio
# stack. Packages installed as build dependencies are deliberately NOT removed:
# other things on the system may need them, and removing dkms or kernel headers
# could break unrelated modules.
#
# Safety: refuses to unload the patched module unless a stock snd-usb-audio is
# actually available to replace it, so you cannot end up with no USB audio
# driver at all.
set -uo pipefail

DKMS_NAME="snd-usb-audio-wave3"; DKMS_VER="1.0"
KREL="$(uname -r)"

say()  { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
ok()   { printf '    \033[32mok\033[0m   %s\n' "$*"; }
warn() { printf '    \033[33mwarn\033[0m %s\n' "$*"; }
die()  { printf '\n\033[31mxx   %s\033[0m\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "run as root:  sudo ./uninstall.sh"
RUSER="${SUDO_USER:-}"
[[ -n "$RUSER" && "$RUSER" != "root" ]] \
  || die "run via sudo from your normal user account, not as root"
UID_N="$(id -u "$RUSER")"; UD="/run/user/$UID_N"
HOME_N="$(getent passwd "$RUSER" | cut -d: -f6)"
[[ -d "$HOME_N" ]] || die "cannot resolve home directory for $RUSER"
runu() { runuser -u "$RUSER" -- env XDG_RUNTIME_DIR="$UD" \
         DBUS_SESSION_BUS_ADDRESS="unix:path=$UD/bus" "$@"; }

# ------------------------------------------------------------ safety check
say "Checking it is safe to remove the module"
STOCK_FOUND=0
for p in "/var/lib/dkms/$DKMS_NAME/original_module/$KREL/$(uname -m)/snd-usb-audio.ko"* \
         "/usr/lib/modules/$KREL/kernel/sound/usb/snd-usb-audio.ko"* \
         "/lib/modules/$KREL/kernel/sound/usb/snd-usb-audio.ko"*; do
	[[ -f "$p" ]] && { STOCK_FOUND=1; ok "stock driver available: $p"; break; }
done
if [[ $STOCK_FOUND -eq 0 ]]; then
	warn "no stock snd-usb-audio found for $KREL."
	warn "  Config files will still be removed, but the module will be left"
	warn "  in place so you are not left without a USB audio driver."
	warn "  Reinstall your kernel package to restore it, then re-run this."
fi

# ------------------------------------------------------------- stop stack
say "Stopping audio stack"
runu systemctl --user stop wireplumber pipewire-pulse.service pipewire-pulse.socket \
     pipewire.service pipewire.socket >/dev/null 2>&1
sleep 2
REF="$(cat /sys/module/snd_usb_audio/refcnt 2>/dev/null || echo 0)"
[[ "$REF" == "0" ]] && ok "snd_usb_audio not in use" \
                    || warn "snd_usb_audio still in use (refcnt $REF); module swap may be skipped"

# ------------------------------------------------------------ remove dkms
say "Removing DKMS module"
if dkms status -m "$DKMS_NAME" 2>/dev/null | grep -q "$DKMS_NAME"; then
	if [[ $STOCK_FOUND -eq 1 ]]; then
		modprobe -r snd_usb_audio 2>/dev/null || warn "could not unload module now"
		dkms remove -m "$DKMS_NAME" -v "$DKMS_VER" --all >/dev/null 2>&1 \
		  && ok "dkms module removed (stock driver restored)" \
		  || warn "dkms remove reported errors"
		rm -rf "/usr/src/$DKMS_NAME-$DKMS_VER"
		depmod -a "$KREL" && ok "depmod updated"
	else
		warn "skipped: no stock driver to fall back to"
	fi
else
	ok "not installed, nothing to remove"
	rm -rf "/usr/src/$DKMS_NAME-$DKMS_VER"
fi

# ----------------------------------------------------------- remove config
say "Removing config files"
for f in "$HOME_N/.config/wireplumber/wireplumber.conf.d/51-wave3.conf" \
         "$HOME_N/.config/pipewire/pipewire.conf.d/51-wave3-quantum.conf"; do
	if [[ -f "$f" ]]; then rm -f "$f" && ok "removed ${f/#$HOME_N/\~}"
	else ok "not present: ${f/#$HOME_N/\~}"; fi
done
# Only remove the directories if WE created them and they are now empty.
for d in "$HOME_N/.config/wireplumber/wireplumber.conf.d" \
         "$HOME_N/.config/pipewire/pipewire.conf.d"; do
	rmdir "$d" 2>/dev/null && ok "removed empty ${d/#$HOME_N/\~}"
done

# -------------------------------------------------------------- reload all
say "Restarting audio stack"
modprobe snd-usb-audio 2>/dev/null
sleep 1
runu systemctl --user start pipewire.socket pipewire-pulse.socket >/dev/null 2>&1
runu systemctl --user start wireplumber >/dev/null 2>&1
sleep 5
ok "restarted"

say "Verifying the system is healthy"
MOD="$(modinfo -F filename snd-usb-audio 2>/dev/null)"
[[ -n "$MOD" ]] && ok "snd-usb-audio present: $MOD" || warn "snd-usb-audio NOT found"
case "$MOD" in *updates/dkms*) warn "patched module still loaded -- reboot to finish" ;; esac
grep -q "" /proc/asound/cards 2>/dev/null && {
	printf '    sound cards:\n'; sed 's/^/      /' /proc/asound/cards; }
for s in pipewire wireplumber pipewire-pulse; do
	printf '    %-14s %s\n' "$s" "$(runu systemctl --user is-active $s 2>&1)"
done

say "Done"
echo "    Build dependencies (dkms, headers, gcc...) were left installed."
echo "    The stock driver's -110 lockup and the mic/stutter behaviour will return."
