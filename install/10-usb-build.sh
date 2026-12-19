#!/bin/bash
# Builds a fresh minimal Debian 13 + Plasma for the Duet 5 onto the USB drive. Internal drive is only read.
set -euo pipefail
U=/dev/sda; K=7.3.9-duet5-bore; M=/mnt/build; W=/home/duet/duet5; H=/home/duet
[ "$EUID" = 0 ]; [ "$(findmnt -nro SOURCE / | sed 's/\[.*//')" = /dev/mmcblk1p4 ]
[ "$(lsblk -dno TRAN $U)" = usb ] && lsblk -dno MODEL $U | grep -q 'SanDisk 3.2Gen1' && [ "$(blockdev --getsize64 $U)" = 61505273856 ] || { echo "not the expected USB drive, stopping"; exit 1; }
for p in ${U}?*; do umount "$p" 2>/dev/null || true; done; umount -R $M 2>/dev/null || true
if lsblk -nro MOUNTPOINTS $U | grep -q .; then echo "USB still in use"; exit 1; fi
echo "== partitions"; wipefs -aq $U; sgdisk -Z $U >/dev/null; cgpt create $U
cgpt add -i 1 -t kernel -b 8192 -s 262144 -l KernelA -S 1 -T 2 -P 10 $U
cgpt add -i 2 -t kernel -b 270336 -s 262144 -l KernelB -S 0 -T 0 -P 0 $U
sgdisk -n 3:532480:0 -t 3:8300 -c 3:duet5-root $U >/dev/null; partprobe $U; udevadm settle; sleep 2
mkfs.btrfs -qf -L duet5-usb ${U}3; mkdir -p $M; umount ${U}3 2>/dev/null || true; mount -o compress=zstd:1,noatime ${U}3 $M
trap 'umount -R $M 2>/dev/null || umount -Rl $M' EXIT
echo "== base system"; debootstrap --variant=minbase --include=ca-certificates,systemd-sysv,locales,gpg trixie $M http://deb.debian.org/debian >/var/tmp/debootstrap.log 2>&1
cat > $M/etc/apt/sources.list <<S
deb http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
deb http://deb.debian.org/debian trixie-backports main contrib non-free non-free-firmware
S
for f in /etc/apt/sources.list.d/*velvet* /etc/apt/trusted.gpg.d/*velvet* /etc/apt/keyrings/*velvet* /usr/share/keyrings/*velvet*; do [ ! -f "$f" ] || install -D -m644 "$f" "$M$f"; done
printf '#!/bin/sh\nexit 101\n' > $M/usr/sbin/policy-rc.d; chmod 755 $M/usr/sbin/policy-rc.d
for d in dev proc sys run; do mount --rbind /$d $M/$d; mount --make-rslave $M/$d; done; cp -L /etc/resolv.conf $M/etc/resolv.conf
cat > $M/root/setup.sh <<'C'
set -euo pipefail; export DEBIAN_FRONTEND=noninteractive LC_ALL=C
apt-get -q update
want(){ local o=() p; for p in "$@"; do if apt-cache show "$p" >/dev/null 2>&1; then o+=("$p"); else echo "NOT AVAILABLE: $p" >&2; fi; done; echo "${o[@]}"; }
I="apt-get -q -y --no-install-recommends install"
$I $(want sudo systemd-timesyncd systemd-zram-generator dbus-user-session udev kmod initramfs-tools zstd xz-utils btrfs-progs e2fsprogs dosfstools exfatprogs gdisk parted cgpt vboot-kernel-utils u-boot-tools device-tree-compiler lz4 curl nano less man-db bash-completion file usbutils pciutils iproute2 iputils-ping openssh-server rsync network-manager wpasupplicant wireless-regdb iw bluez rfkill qrtr-tools rmtfs fonts-noto-core fonts-noto-color-emoji fonts-liberation)
apt-mark hold rmtfs
$I -t trixie-backports $(want libgl1-mesa-dri mesa-vulkan-drivers mesa-va-drivers libegl-mesa0 libglx-mesa0 libgbm1 pipewire pipewire-pulse pipewire-alsa wireplumber libspa-0.2-bluetooth)
$I $(want mesa-utils vulkan-tools alsa-ucm-conf alsa-utils rtkit sddm sddm-theme-breeze plasma-desktop plasma-workspace plasma-session-wayland plasma-session-x11 kwin-x11 kwin-wayland xwayland xserver-xorg-core xserver-xorg-input-libinput xinit x11-xserver-utils plasma-nm plasma-pa powerdevil power-profiles-daemon bluedevil kscreen kde-config-sddm kde-config-gtk-style breeze breeze-gtk-theme breeze-icon-theme qml6-module-org-kde-breeze systemsettings polkit-kde-agent-1 xdg-desktop-portal-kde xdg-user-dirs kio-extras udisks2 upower iio-sensor-proxy maliit-keyboard plasma-systemmonitor plasma-discover packagekit appstream apt-config-icons dolphin konsole ark kate kde-spectacle firefox-esr gamemode gamescope mangohud libcanberra-pulse sound-theme-freedesktop ocean-sound-theme libgtk2.0-0t64 libopenal1 libibus-1.0-5 libnm0 libxss1 zenity bubblewrap lsof velvet-tools)
echo 'en_US.UTF-8 UTF-8' > /etc/locale.gen; locale-gen; echo LANG=en_US.UTF-8 > /etc/default/locale
ln -sf /usr/share/zoneinfo/Etc/UTC /etc/localtime; echo Etc/UTC > /etc/timezone; echo duet5 > /etc/hostname; printf '127.0.0.1 localhost\n127.0.1.1 duet5\n' > /etc/hosts
groupadd -g 1001 duet; useradd -m -u 1001 -g 1001 -s /bin/bash -G sudo,video,audio,input,render,netdev,plugdev,bluetooth duet 2>/dev/null || useradd -m -u 1001 -g 1001 -s /bin/bash -G sudo,video,audio,input,render,netdev,plugdev duet
systemctl enable ssh NetworkManager bluetooth sddm rmtfs qrtr-ns systemd-timesyncd fstrim.timer; systemctl set-default graphical.target; apt-get clean
C
echo "== packages"; chroot $M /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin TERM=dumb bash /root/setup.sh </dev/null; rm $M/root/setup.sh $M/usr/sbin/policy-rc.d
echo "== Duet 5 hardware"; mkdir -p $M/lib/firmware/updates
for d in qcom ath10k qca; do [ ! -d /lib/firmware/$d ] || cp -aL /lib/firmware/$d $M/lib/firmware/updates/; done; cp -a /lib/firmware/rmtfs $M/lib/firmware/
mkdir -p $M/etc/systemd/system/rmtfs.service.d; printf '[Service]\nExecStart=\nExecStart=/usr/bin/rmtfs -r -s -v -o /lib/firmware/rmtfs\n' > $M/etc/systemd/system/rmtfs.service.d/duet5.conf
Q=$M/usr/share/alsa/ucm2; mkdir -p $Q/Qualcomm/sc7180/rt5682-max98357a-homestar $Q/conf.d/SC7180; cp $W/homestar-audio/*.conf $Q/Qualcomm/sc7180/rt5682-max98357a-homestar/
ln -sfn ../../Qualcomm/sc7180/rt5682-max98357a-homestar/sc7180-rt5682-max98357a-1mic.conf $Q/conf.d/SC7180/sc7180-rt5682-max98357a-1mic.conf
[ ! -d /etc/X11/xorg.conf.d ] || { mkdir -p $M/etc/X11; cp -a /etc/X11/xorg.conf.d $M/etc/X11/; }
S=$W/upstream/CachyOS-Settings/usr/lib; grep -vE 'nmi_watchdog|unprivileged_userns_clone' $S/sysctl.d/70-cachyos-settings.conf > $M/etc/sysctl.d/70-cachyos-settings.conf
cp $S/systemd/zram-generator.conf $M/etc/systemd/; cp $S/udev/rules.d/30-zram.rules $S/udev/rules.d/60-ioschedulers.rules $M/etc/udev/rules.d/; cp $S/tmpfiles.d/thp.conf $M/etc/tmpfiles.d/
echo "== account, Wi-Fi, SSH"; printf 'duet:%s\n' "$(getent shadow duet | cut -d: -f2)" | chroot $M /usr/sbin/chpasswd -e; chroot $M /usr/bin/passwd -l root
cp -a /etc/NetworkManager/system-connections/. $M/etc/NetworkManager/system-connections/; cp -a /etc/ssh/ssh_host_* $M/etc/ssh/
install -d -m700 -o 1001 -g 1001 $M$H/.ssh; install -m600 -o 1001 -g 1001 $H/.ssh/authorized_keys $M$H/.ssh/
printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no\n' > $M/etc/ssh/sshd_config.d/10-keys-only.conf
cp -a /usr/local/bin/FEX* $M/usr/local/bin/; printf '%s\n' ':FEX-x86:M:0:\x7fELF\x01\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x03\x00:\xff\xff\xff\xff\xff\xfe\xfe\x00\x00\x00\x00\xff\xff\xff\xff\xff\xfe\xff\xff\xff:/usr/local/bin/FEX:POCF' ':FEX-x86_64:M:0:\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x3e\x00:\xff\xff\xff\xff\xff\xfe\xfe\x00\x00\x00\x00\xff\xff\xff\xff\xff\xfe\xff\xff\xff:/usr/local/bin/FEX:POCF' > $M/etc/binfmt.d/fex.conf
echo "== kernel"; T=$(mktemp -d -p /var/tmp); tar xzf $W/$K.tar.gz -C "$T"; mkdir -p $M/usr/lib/modules; cp -R "$T/lib/modules/$K" $M/usr/lib/modules/
cp -R "$T"/boot/. $M/boot/; rm -rf "$T"; R=$(blkid -s UUID -o value ${U}3); echo "UUID=$R / btrfs compress=zstd:1,noatime 0 0" > $M/etc/fstab
mkdir -p $M/etc/velvettools; printf 'flash=manual\nmain_part=auto\ntest_part=auto\ninit_gen_hook=n\n' > $M/etc/velvettools/config; echo 'sc7180-trogdor-homestar-*.dtb' > $M/etc/velvettools/dtbs; : > $M/boot/cmdline-custom
chroot $M /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin CUSTOM_ROOT_PARAMETER="root=UUID=$R" CUSTOM_SUFFIX=-main NO_FLASH=1 bash -c "depmod $K && update-initramfs -c -k $K && vtbuild $K" </dev/null
I=$M/boot/vmlinux.kpart-initrd-$K-main; [ "$(stat -c %s "$I")" -le 134217728 ]; dd if="$I" of=${U}1 bs=4M conv=fsync status=none; cmp -n "$(stat -c %s "$I")" "$I" ${U}1
sync; cgpt show $U; df -h $M | tail -1; echo "packages: $(chroot $M dpkg -l | grep -c ^ii) (Velvet: $(dpkg -l | grep -c ^ii))"
