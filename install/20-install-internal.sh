#!/bin/bash
# Installs the running USB system onto the Duet's internal drive with 3 partitions.
# Without --erase-internal it only checks. With it, EVERYTHING on the internal drive is erased.
set -euo pipefail
T=/dev/mmcblk1; K=$(uname -r); M=/mnt/target; GO=${1:-}
stop(){ echo "STOP: $*"; exit 1; }
[ "$EUID" = 0 ] || stop "run with sudo"
grep -qi homestar /proc/device-tree/compatible || stop "not a Duet 5"
[ "$(findmnt -nro SOURCE / | sed 's/\[.*//')" = /dev/sda3 ] || stop "not running from the USB system"
[ "$K" = 7.3.9-duet5-bore ] && [ -f "/boot/Image-$K" ] || stop "unexpected kernel $K"
[ -b ${T}boot0 ] && [ "$(lsblk -dno TRAN $T)" = mmc ] || stop "$T is not the internal drive"
A=$(lsblk -nro MOUNTPOINTS $T | tr -d '\n'); [ -z "$A" ] || stop "internal drive in use: $A"
for t in cgpt sgdisk rsync mkfs.btrfs vtbuild partprobe wipefs; do command -v $t >/dev/null || stop "missing $t"; done
grep -q 1 /sys/class/power_supply/*/online 2>/dev/null || stop "charger not connected"
USED=$(df --output=used -BM / | tail -1 | tr -dc 0-9); [ "$USED" -lt 45000 ] || stop "too much data to copy"
echo "checks passed: will copy ${USED} MB from USB to $T ($(lsblk -dno SIZE $T))"
[ "$GO" = --erase-internal ] || { echo "check only, nothing changed"; exit 0; }
echo "== erase and partition"; wipefs -aq $T; sgdisk -Z $T >/dev/null; cgpt create $T
cgpt add -i 1 -t kernel -b 8192 -s 262144 -l KernelA -S 0 -T 0 -P 0 $T
cgpt add -i 2 -t kernel -b 270336 -s 262144 -l KernelB -S 0 -T 0 -P 0 $T
sgdisk -n 3:532480:0 -t 3:8300 -c 3:duet5-root $T >/dev/null; partprobe $T; udevadm settle; sleep 2
umount ${T}p3 2>/dev/null || true; mkfs.btrfs -qf -L duet5 ${T}p3; mkdir -p $M; mount -o compress=zstd:1,noatime,ssd ${T}p3 $M
trap 'umount -R $M 2>/dev/null || umount -Rl $M' EXIT
echo "== copy system"; rsync -aHAXx --exclude='/tmp/*' --exclude='/var/tmp/*' --exclude='/mnt/*' --exclude='/media/*' --exclude='/home/*/.cache/*' / $M/ || { r=$?; [ $r = 24 ] || stop "copy failed ($r)"; }
mkdir -p $M/{dev,proc,sys,run,tmp,mnt,media,var/tmp}; chmod 1777 $M/tmp $M/var/tmp
btrfs subvolume create $M/swap >/dev/null; btrfs filesystem mkswapfile --size 4g $M/swap/swapfile >/dev/null
R=$(blkid -s UUID -o value ${T}p3); printf 'UUID=%s / btrfs compress=zstd:1,noatime 0 0\n/swap/swapfile none swap defaults,pri=10 0 0\n' "$R" > $M/etc/fstab
echo "== kernel"; for d in dev proc sys run; do mount --rbind /$d $M/$d; mount --make-rslave $M/$d; done
chroot $M /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin CUSTOM_ROOT_PARAMETER="root=UUID=$R" CUSTOM_SUFFIX=-main NO_FLASH=1 vtbuild "$K" </dev/null >/var/tmp/vtbuild.log 2>&1 || { tail -20 /var/tmp/vtbuild.log; stop "kernel packing failed"; }
I=$M/boot/vmlinux.kpart-initrd-$K-main; Z=$(stat -c %s "$I"); [ "$Z" -le 134217728 ] || stop "kernel image too big"
for p in 1 2; do dd if="$I" of=${T}p$p bs=4M conv=fsync status=none; cmp -n "$Z" "$I" ${T}p$p; vbutil_kernel --verify ${T}p$p --verbose | grep -q "root=UUID=$R" || true; done
cgpt add -i 1 -S 1 -T 2 -P 10 $T; cgpt add -i 2 -S 1 -T 2 -P 5 $T
echo "== verify"; vbutil_kernel --verify ${T}p1 --verbose | grep -o "root=UUID=[^ ]*"; cat $M/etc/fstab
[ -x $M/sbin/init ] && [ -s "$M/usr/lib/modules/$K/modules.dep" ] && [ -s $M/lib/firmware/rmtfs/modem_fs1 ] && [ -s $M/home/duet/.ssh/authorized_keys ] || stop "copied system incomplete"
sync; btrfs scrub start -B ${T}p3 | grep -iE 'status|error'; cgpt show $T | grep -A3 Label; df -h $M | tail -1; echo INSTALLED
