#!/bin/bash
# Builds the bootable disk image. Run as root on an arm64 Debian/Ubuntu machine (the GitHub workflow does this).
# Usage: build-image.sh KERNEL.tar.gz libvulkan_freedreno.so LIBCAMERA.tar.gz OUTPUT.img
set -euo pipefail
K=7.3.9-duet5-bore-cam2
KERNEL_SHA=cc0f725fcc7856921f7c01f23c1f36fb8f12eaafe5cfc4955e62d28d8430b688
MESA_SHA=bbf9f43c753b8ebb71724322d7dc6b1cb992aaa3d5426fa49fce93af5c59f977
LIBCAMERA_SHA=a5eb888d0a1e9398b9dec59a57a0e9ab4e9a633715d462b176702bae223233fc
# modem firmware (runs the Wi-Fi), as published by Velvet OS. Not available in Debian.
MODEM=https://raw.githubusercontent.com/velvet-os/imagebuilder/d0e32d33f8b6c7a6a9e8f376b8cb632a8031e5cd/systems/chromebook_trogdor/extra-files/lib/firmware/qcom/sc7180-trogdor/modem-nolte
MBA_SHA=5921570c371c8326686eab3bcdd616aafac31027334169c6fbcf06a91fd1e406
QDSP_SHA=821409c327ae9080ef2595e6c403d5acf298bed534fb4f14fe20bebfca39e49b
KERNEL=$(readlink -f "$1"); MESA=$(readlink -f "$2"); LIBCAMERA=$(readlink -f "$3"); OUT=$(readlink -m "${4:?see usage}"); REPO=$(dirname "$(dirname "$(readlink -f "$0")")"); M=$(mktemp -d)
[ "$EUID" = 0 ] && [ "$(uname -m)" = aarch64 ] || { echo "needs root on an arm64 machine"; exit 1; }
echo "$KERNEL_SHA  $KERNEL" | sha256sum -c; echo "$MESA_SHA  $MESA" | sha256sum -c; echo "$LIBCAMERA_SHA  $LIBCAMERA" | sha256sum -c
echo "== disk image"; rm -f "$OUT"; truncate -s 6800M "$OUT"; cgpt create "$OUT"
cgpt add -i 1 -t kernel -b 8192 -s 262144 -l KernelA -S 1 -T 2 -P 10 "$OUT"
cgpt add -i 2 -t kernel -b 270336 -s 262144 -l KernelB -S 0 -T 0 -P 0 "$OUT"
sgdisk -n 3:532480:0 -t 3:8300 -c 3:duet5-root "$OUT" >/dev/null
L=$(losetup -Pf --show "$OUT"); trap 'umount -R $M 2>/dev/null || umount -Rl $M 2>/dev/null || true; losetup -d $L' EXIT; udevadm settle
mkfs.btrfs -qf -L duet5-usb "${L}p3"; mount -o compress=zstd:9,noatime "${L}p3" "$M"; U=$(blkid -s UUID -o value "${L}p3")
echo "== base system"
debootstrap --variant=minbase --keyring=/usr/share/keyrings/debian-archive-keyring.gpg --include=ca-certificates,systemd-sysv,locales,gpg trixie "$M" http://deb.debian.org/debian > /tmp/debootstrap.log 2>&1 || { tail -20 /tmp/debootstrap.log; exit 1; }
S='main contrib non-free non-free-firmware'; D=http://deb.debian.org
printf 'deb %s/debian trixie %s\ndeb %s/debian trixie-updates %s\ndeb %s/debian-security trixie-security %s\ndeb %s/debian trixie-backports %s\n' $D "$S" $D "$S" $D "$S" $D "$S" > "$M/etc/apt/sources.list"
printf 'Types: deb\nURIs: https://repo.velvet-os.org/repo/\nSuites: stable\nComponents: main\nSigned-By: /etc/apt/keyrings/velvet_repo.asc\n' > "$M/etc/apt/sources.list.d/velvet_repo.sources"
cp -a --no-preserve=ownership "$REPO/rootfs/." "$M/"
printf '#!/bin/sh\nexit 101\n' > "$M/usr/sbin/policy-rc.d"; chmod 755 "$M/usr/sbin/policy-rc.d"
mount --bind /dev "$M/dev"; mount -t devpts -o ptmxmode=666 devpts "$M/dev/pts"; mount -t proc proc "$M/proc"; mount -t sysfs sysfs "$M/sys"; mount -t tmpfs tmpfs "$M/run"; rm -f "$M/etc/resolv.conf"; cp -L /etc/resolv.conf "$M/etc/resolv.conf"
cat > "$M/root/setup.sh" <<'C'
set -euo pipefail; export DEBIAN_FRONTEND=noninteractive LC_ALL=C
I="apt-get -q -y --no-install-recommends -o Dpkg::Options::=--force-confold install"
# keep the Duet 5 speaker settings when Debian's alsa-ucm-conf is installed or updated
dpkg-divert --local --no-rename --add /usr/share/alsa/ucm2/conf.d/SC7180/sc7180-rt5682-max98357a-1mic.conf
apt-get -q update
$I sudo systemd-timesyncd systemd-zram-generator dbus-user-session udev kmod initramfs-tools zstd xz-utils btrfs-progs e2fsprogs dosfstools exfatprogs gdisk parted cgpt vboot-kernel-utils u-boot-tools device-tree-compiler lz4 curl nano less man-db bash-completion file usbutils pciutils iproute2 iputils-ping rsync python3 network-manager wpasupplicant wireless-regdb iw bluez rfkill qrtr-tools rmtfs firmware-qcom-soc firmware-atheros fonts-noto-core fonts-noto-color-emoji fonts-liberation velvet-tools
$I -t trixie-backports libgl1-mesa-dri mesa-vulkan-drivers mesa-va-drivers libegl-mesa0 libglx-mesa0 libgbm1 pipewire pipewire-pulse pipewire-alsa wireplumber libspa-0.2-bluetooth libspa-0.2-libcamera
$I mesa-utils vulkan-tools alsa-ucm-conf alsa-utils rtkit sddm sddm-theme-breeze plasma-desktop plasma-workspace kwin-x11 kwin-wayland xwayland xserver-xorg-core xserver-xorg-input-libinput xinit x11-xserver-utils plasma-nm plasma-pa power-profiles-daemon powerdevil bluedevil kscreen kde-config-sddm kde-config-gtk-style breeze breeze-gtk-theme breeze-icon-theme qml6-module-org-kde-breeze systemsettings polkit-kde-agent-1 xdg-desktop-portal-kde xdg-user-dirs kio-extras udisks2 upower iio-sensor-proxy maliit-keyboard qtwayland5 qt6-wayland qt6-virtualkeyboard-plugin libqt6sensors6 plasma-systemmonitor plasma-discover packagekit appstream apt-config-icons dolphin konsole ark kate kde-spectacle firefox-esr gamemode gamescope mangohud libcanberra-pulse sound-theme-freedesktop ocean-sound-theme zenity bubblewrap lsof
# libraries the Steam client and the Mesa 26.3.2 driver need
$I libgtk2.0-0t64 libopenal1 libibus-1.0-5 libnm0 libxss1 libcanberra-gtk3-module libdisplay-info2 libxcb-keysyms1 libxshmfence1 libxcb-present0 libxcb-dri3-0 libxcb-sync1 libxcb-randr0 libxcb-xfixes0 libxcb-shm0 libx11-xcb1 libdrm2 libudev1
echo 'en_US.UTF-8 UTF-8' > /etc/locale.gen; locale-gen; echo LANG=en_US.UTF-8 > /etc/default/locale; ln -sf /usr/share/zoneinfo/Etc/UTC /etc/localtime
echo duet5 > /etc/hostname; printf '127.0.0.1 localhost\n127.0.1.1 duet5\n' > /etc/hosts
useradd -m -u 1000 -s /bin/bash -G sudo,video,audio,input,render,netdev,plugdev,bluetooth duet; echo duet:duet | chpasswd; passwd -l root
mkdir -p /var/lib/sddm; printf '[Last]\nUser=duet\nSession=/usr/share/wayland-sessions/plasma.desktop\n' > /var/lib/sddm/state.conf; chown -R sddm: /var/lib/sddm
test -f /usr/share/xsessions/plasmax11.desktop; test -f /usr/share/wayland-sessions/plasma.desktop; test -f /usr/share/applications/com.github.maliit.keyboard.desktop
systemctl enable NetworkManager bluetooth sddm rmtfs qrtr-ns systemd-timesyncd fstrim.timer duet5-firstboot duet5-camera-tuning duet5-sync-state; systemctl set-default graphical.target
dpkg -l | tail -n +6 | grep -vE '^(ii|hi)' && exit 1; apt-get clean; rm -rf /var/lib/apt/lists/*
C
run(){ chroot "$M" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin TERM=dumb "$@" </dev/null; }
echo "== packages"; run bash /root/setup.sh > /tmp/packages.log 2>&1 || { tail -30 /tmp/packages.log; exit 1; }
echo "== firmware and driver"; F="$M/usr/lib/firmware"; mkdir -p "$F/rmtfs" "$F/qcom/sc7180-trogdor/modem-nolte"
for f in mba.mbn qdsp6sw.mbn; do curl -sfL --retry 3 -o "$F/qcom/sc7180-trogdor/modem-nolte/$f" "$MODEM/$f"; done
(cd "$F/qcom/sc7180-trogdor/modem-nolte"; printf '%s  mba.mbn\n%s  qdsp6sw.mbn\n' $MBA_SHA $QDSP_SHA | sha256sum -c)
for f in modem_fs1 modem_fs2 modem_fsc modem_fsg; do truncate -s 2M "$F/rmtfs/$f"; done   # blank, the Duet 5 has no mobile network
for f in qcom/a630_sqe.fw qcom/a630_gmu.bin qcom/venus-5.4/venus.mbn ath10k/WCN3990/hw1.0/wlanmdsp.mbn ath10k/WCN3990/hw1.0/board-2.bin qca/crnv32.bin qca/crbtfw32.tlv; do test -s "$F/$f" || { echo "missing firmware $f"; exit 1; }; done
V="$M/usr/local/lib/mesa-26.3.2"; install -D -m644 "$MESA" "$V/libvulkan_freedreno.so"
echo '{"ICD":{"api_version":"1.4.305","library_arch":"64","library_path":"/usr/local/lib/mesa-26.3.2/libvulkan_freedreno.so"},"file_format_version":"1.0.1"}' > "$V/freedreno.json"
run ldd /usr/local/lib/mesa-26.3.2/libvulkan_freedreno.so | grep 'not found' && { echo "driver has missing libraries"; exit 1; }
run /usr/local/sbin/duet5-camera-tuning --help >/dev/null; run test -x /usr/sbin/debugfs
echo "== camera"; tar xzf "$LIBCAMERA" -C "$M" --no-same-owner; run ldconfig
# PipeWire has to use our libcamera. If Debian moves it to a newer libcamera, libcamera/duet5-*.patch must be updated too.
run ldd /usr/lib/aarch64-linux-gnu/spa-0.2/libcamera/libspa-libcamera.so > /tmp/camera.log
grep -q '=> /usr/local/lib/aarch64-linux-gnu/libcamera.so' /tmp/camera.log && ! grep 'not found' /tmp/camera.log || { cat /tmp/camera.log; echo "PipeWire does not use the Duet 5 libcamera"; exit 1; }
test -s "$M/usr/local/lib/aarch64-linux-gnu/libcamera/ipa/ipa_soft_simple.so.sign"
echo "== kernel"; T=$(mktemp -d); tar xzf "$KERNEL" -C "$T"; mkdir -p "$M/usr/lib/modules"; cp -R "$T/lib/modules/$K" "$M/usr/lib/modules/"; cp -R "$T/boot/." "$M/boot/"; rm -rf "$T"
echo "UUID=$U / btrfs compress=zstd:1,noatime 0 0" > "$M/etc/fstab"; : > "$M/boot/cmdline-custom"; touch "$M/etc/duet5-firstboot"
run CUSTOM_ROOT_PARAMETER="root=UUID=$U" CUSTOM_SUFFIX=-main NO_FLASH=1 bash -ec "depmod $K; update-initramfs -c -k $K; vtbuild $K"
I="$M/boot/vmlinux.kpart-initrd-$K-main"; Z=$(stat -c %s "$I"); [ "$Z" -le 134217728 ]; dd if="$I" of="${L}p1" bs=4M conv=fsync status=none; cmp -n "$Z" "$I" "${L}p1"
echo "== clean up and check"; rm -f "$M/root/setup.sh" "$M/usr/sbin/policy-rc.d" "$M/boot/to-update" "$M/boot/norebuild" "$M/etc/resolv.conf" "$M/var/lib/dbus/machine-id" "$M"/var/log/*.log "$M"/var/log/apt/*; : > "$M/etc/machine-id"
vbutil_kernel --verify "${L}p1" --verbose | grep -q "root=UUID=$U"; for m in system_heap i2c-qcom-cci at24 ov5675 ov8856 dw9768 qcom-camss; do grep -q "/$m\.ko" "$M/usr/lib/modules/$K/modules.dep" || { echo "kernel without camera module $m"; exit 1; }; done; test -s "$M/usr/lib/modules/$K/modules.dep"; test -x "$M/sbin/init"
(cd "$REPO/rootfs"; find . -type f -o -type l | while read -r f; do if [ -L "$f" ]; then [ "$(readlink "$f")" = "$(readlink "$M/$f")" ]; else cmp -s "$f" "$M/$f"; fi || { echo "a package replaced $f"; exit 1; }; done)
[ -z "$(ls -A "$M/etc/NetworkManager/system-connections")" ]; [ ! -e "$M/etc/ssh/ssh_host_rsa_key" ]
for p in /proc/[0-9]*; do case "$(readlink "$p/root")" in "$M"*) kill "${p#/proc/}" || true;; esac; done; sleep 2
sync; umount -R "$M"; mount "${L}p3" "$M"; df -h "$M" | tail -1; fstrim "$M"; umount "$M"; btrfs check "${L}p3" 2>&1 | grep -iE 'found|error'; cgpt show "$OUT" | grep -A3 Label; echo "BUILT $OUT"
