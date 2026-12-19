#!/bin/bash
# Usage: sudo ./30-kernel-update.sh KERNEL.tar.gz test   add a kernel and boot it ONCE from slot B
#        sudo ./30-kernel-update.sh KERNEL.tar.gz keep   after a good test: make slot B the default
# Slot A is never written, so holding the power button always leads back to the old kernel.
set -euo pipefail
stop(){ echo "STOP: $*"; exit 1; }
[ "$EUID" = 0 ] || stop "run with sudo"
TAR=$(readlink -f "${1:?kernel tar.gz}"); MODE=${2:?test or keep}; K=$(basename "$TAR" .tar.gz)
grep -qi homestar /proc/device-tree/compatible || stop "not a Duet 5 (homestar)"
ROOT=$(findmnt -nro SOURCE / | sed 's/\[.*//'); DISK=/dev/$(lsblk -ndo PKNAME "$ROOT"); B=${ROOT%3}2
[[ "$ROOT" == *p3 ]] || stop "unexpected root partition $ROOT"
T2=$(cgpt show -i 2 -t "$DISK"); [ "${T2^^}" = FE3A2A5D-4F32-41A7-B725-ACCC3285A309 ] || stop "$B is not a ChromeOS kernel slot"
[ "$(cgpt show -i 1 -S "$DISK")" = 1 ] || stop "slot A is not marked good, so there is no safe fallback"
if [ "$MODE" = keep ]; then
  [ "$(uname -r)" = "$K" ] || stop "not running $K, nothing changed"
  cgpt add -i 2 -S 1 -T 2 -P 15 "$DISK"; cgpt show "$DISK"; exit 0
fi
[ "$MODE" = test ] || stop "second argument must be test or keep"
[ "$K" != "$(uname -r)" ] || stop "already running $K"
[ "$(df --output=avail -m / | tail -1)" -ge 1500 ] || stop "less than 1.5 GB free"
U=$(findmnt -nro UUID /); T=$(mktemp -d -p /var/tmp); trap 'rm -rf "$T"' EXIT
tar xzf "$TAR" -C "$T"                       # never unpack over /, /lib is a symlink
[ -f "$T/boot/Image-$K" ] && [ -d "$T/lib/modules/$K" ] || stop "archive does not contain $K"
rm -rf "/usr/lib/modules/$K"; cp -R "$T/lib/modules/$K" /usr/lib/modules/; cp -R "$T"/boot/. /boot/; depmod "$K"
[ -f "/boot/initrd.img-$K" ] && update-initramfs -u -k "$K" || update-initramfs -c -k "$K"
# a suffix makes vtbuild stop before its automatic flashing and slot A promotion
CUSTOM_ROOT_PARAMETER="root=UUID=$U" CUSTOM_SUFFIX=-test NO_FLASH=1 vtbuild "$K"
IMG=/boot/vmlinux.kpart-initrd-$K-test; Z=$(stat -c %s "$IMG")
[ "$Z" -le "$(blockdev --getsize64 "$B")" ] || stop "image too big for $B"
dd if="$IMG" of="$B" bs=4M conv=fsync status=none; cmp -n "$Z" "$IMG" "$B"
vbutil_kernel --verify "$B" --verbose | grep -q "root=UUID=$U" || stop "slot B does not point at this system"
cgpt add -i 2 -S 0 -T 1 -P 15 "$DISK"; cgpt show "$DISK" | grep -A3 Label
echo "READY: the next start uses $K once"
