# Debian for the Lenovo Chromebook Duet 5

A slim **Debian 13 (trixie) with KDE Plasma 6**, Linux 7.3.9 and a working Steam setup for the
**Lenovo Chromebook Duet 5** (board name *homestar*, Snapdragon 7c Gen 2 / SC7180).

> This project builds on **[Velvet OS](https://github.com/velvet-os)**, which did the hard work of getting
> Debian running on these devices. See [Credits](#credits).

**Unofficial and without warranty.** Not connected to Debian, Lenovo, Google, Valve or Velvet OS.
Installing to the internal drive **erases ChromeOS and all your files**. Try it from USB first.

## What works

| | |
|---|---|
| Wi-Fi, Bluetooth, touchscreen, keyboard, trackpad, speakers, GPU | working |
| Steam (ARM64) with Proton 11, tested with Megabonk | working |
| Use as a tablet: on-screen keyboard on the login screen and desktop | working |
| Automatic screen rotation with the keyboard detached | working |
| Sleep | not tested |
| Installing this image to the internal drive (`duet5-install`) | not tested yet; an earlier version of the script was used for the first install |
| Cameras, from image v3 on (pre-release, not yet tested on other devices; about 15 fps in dim light; the rear camera cannot focus on close objects yet) | working |
| Headset microphone, video output over USB-C | not tested |

Made and used on one homestar rev3 with 4 GB RAM. Other Duet 5 models should work but have not been tried.
Other Chromebooks are **not** supported, not even the Duet 3.

## Install

You need a USB drive (8 GB or more, it will be erased) and a backup of anything you want to keep.

### 1. Turn on developer mode (erases local ChromeOS data)

1. With the tablet on, hold **Power + Volume Up + Volume Down** for 10 seconds until the recovery screen shows.
   With the keyboard attached, **Esc + Refresh + Power** does the same.
2. Press **Ctrl + D** (or both volume buttons without a keyboard) and confirm.
3. Wait until ChromeOS starts again. This can take 10 minutes.

### 2. Allow starting from USB

On the ChromeOS login screen press **Ctrl + Alt + F2** (the → key), log in as `root` and run:

```
crossystem dev_boot_usb=1 dev_boot_signed_only=0
```

### 3. Write the image to the USB drive

Download `duet5-debian13.img.xz` from [Releases](../../releases) and write it with
[balenaEtcher](https://etcher.balena.io). On Linux you can use the terminal instead:

```
sha256sum -c SHA256SUMS
lsblk -d -o NAME,SIZE,MODEL,TRAN
```

Find your USB drive in that list, then replace `sdX` with its name. **The wrong name erases the wrong drive.**

```
xzcat duet5-debian13.img.xz | sudo dd of=/dev/sdX bs=4M conv=fsync status=progress
```

### 4. Start from USB

Plug the drive in, restart, and press **Ctrl + U** on the developer screen.
If it seems stuck at the start, unplug the drive and plug it back in once.

Log in as **`duet`** with the password **`duet`**. Change it first, in Konsole:

```
passwd
```

Set your time zone too (example: Toronto):

```
sudo timedatectl set-timezone America/Toronto
```

**Without the keyboard:** the login screen has a button for an on-screen keyboard. On the desktop it opens when you tap a text field.
Steam and Windows games may not open it by themselves.
This needs the **Plasma (Wayland)** session, which is preselected. **Plasma (X11)** can be chosen on the login screen instead, but has no on-screen keyboard on the desktop.

### 5. Install to the internal drive (optional, erases it)

Connect the charger, then:

```
sudo duet5-install
```

It explains what it will do and only starts after you type `ERASE`. Your account and settings are copied along.

**Camera calibration:** the factory colour and lens data of the cameras exists only in ChromeOS and may not be shared in this image.
When started from USB, the system therefore reads it from the internal drive (without changing anything there) and keeps it in `/var/lib/duet5-camera`.
`duet5-install` checks this again before erasing. Without it the cameras work, with plain colours. If ChromeOS is already gone, unzip a
[recovery image](https://support.google.com/chromebook/answer/1080595) for the Duet 5 and run `sudo duet5-camera-tuning --source chromeos_….bin`.
When it finishes, shut down, remove the USB drive, start again and press **Ctrl + D**.

### 6. Steam (optional)

```
duet5-install-steam
```

This downloads Steam from Valve's servers. Then open **Steam (ARM64)** from the app menu.
For Windows games choose *Proton 11.0 (ARM64)* under Properties > Compatibility.

### 7. Google Chrome (optional)

Firefox is included. The Chrome file on Google's website is often the Intel version, which cannot be installed here. Use:

```
duet5-install-chrome
```

## Going back to ChromeOS

Make a recovery drive with Google's [Chromebook Recovery Utility](https://support.google.com/chromebook/answer/1080595),
open the recovery screen as in step 1 and plug it in. That erases Debian.

Do not press Space or Enter on the developer screen: it can turn developer mode off, and Debian will not start until you turn it on again.

## Updating

Debian packages update through Discover or `sudo apt update && sudo apt full-upgrade`. The kernel does not update by itself:

```
sudo duet5-kernel-update 7.3.9-duet5-bore-cam.tar.gz test
```

Restart and try it. If it works:

```
sudo duet5-kernel-update 7.3.9-duet5-bore-cam.tar.gz keep
```

If it does not start, hold the power button until the tablet turns off and start again: it returns to the old kernel.

## Build the image yourself

On GitHub: fork this repository, copy the files of release `v1.2` into a release `v1.2` of your fork, and run the **Build image** workflow.

On any arm64 Debian or Ubuntu machine:

```
sudo apt install git curl debootstrap debian-archive-keyring cgpt gdisk btrfs-progs vboot-kernel-utils
git clone https://github.com/Pathansan/duet5-linux && cd duet5-linux
curl -LO https://github.com/Pathansan/duet5-linux/releases/download/v1.2/7.3.9-duet5-bore-cam.tar.gz
curl -LO https://github.com/Pathansan/duet5-linux/releases/download/v1.2/libvulkan_freedreno-26.3.2-arm64.so
curl -LO https://github.com/Pathansan/duet5-linux/releases/download/v1.2/libcamera-0.7.1-duet5.tar.gz
sudo bash image/build-image.sh 7.3.9-duet5-bore-cam.tar.gz libvulkan_freedreno-26.3.2-arm64.so libcamera-0.7.1-duet5.tar.gz duet5.img
```

**Kernel**, on an x86 machine with podman:

```
cd kernel && podman build -t duet5-kbuild .
curl -LO https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-7.3.9.tar.xz
tar xf linux-7.3.9.tar.xz && mv linux-7.3.9 src
podman run --rm -v "$PWD:/k" duet5-kbuild bash -c 'bash /k/prep.sh && bash /k/build.sh'
```

**Mesa driver**, on an x86 machine with podman:

```
cd mesa && podman build --platform linux/amd64 -t duet5-mesa .
curl -LO https://archive.mesa3d.org/mesa-26.3.2.tar.xz
tar xf mesa-26.3.2.tar.xz && mv mesa-26.3.2 src
podman run --rm -v "$PWD:/m" duet5-mesa bash /m/build.sh
```

**Camera library**, on an arm64 machine with Debian 13: `libcamera/build.sh` lists what it needs. It has to be the libcamera version
that PipeWire in trixie-backports uses; the image build stops if it is not.

## Already running Debian or Velvet OS? The Steam fixes

If DXVK games crash or run slowly on an Adreno 618, look at [`steam`](rootfs/usr/local/bin/steam). Measured in Megabonk's main menu at 1280x720, vsync off:

| Mesa | `tu_override_uncached_as_cache_coherent` | Result |
|---|---|---|
| 25.0.7, 25.1.9 | not supported | 45 fps |
| 25.2.8, 25.3.6, 26.1.6 | n/a | GPU hang after about 13 s |
| 26.2.8, 26.3.2 | `true` (set by Proton's FEX) | 27-29 fps |
| 26.3.2 | `false` | 38-41 fps, less steady |

* **Hang:** starts with Mesa commit `13e6dfb45f0`, worked around by `a70d2af590d` in 26.2.
* **Slowdown:** Proton 11 turns on an option Mesa has understood since `103887766cb`. Start Steam with `tu_override_uncached_as_cache_coherent=false`.
* **Black picture in fullscreen (X11):** set `WindowsBlockCompositing=false` under `[Compositing]` in `~/.config/kwinrc`. Costs about 2% fps. The root cause was not found.

## Credits

* **[Velvet OS](https://github.com/velvet-os)** and **[hexdump0815](https://github.com/hexdump0815)**: the original project. Device support, the base kernel configuration, the modem firmware and the Xorg settings come from [imagebuilder](https://github.com/velvet-os/imagebuilder) (GPL-3.0); kernel images are packed with [velvet-tools](https://github.com/velvet-os/velvet-tools) (MIT).
* **homestar-audio-patch** by luk, distributed by Velvet OS: the sound profile.
* **[BORE scheduler](https://github.com/firelzrd/bore-scheduler)** by Masahito Suzuki, and **[CachyOS](https://github.com/CachyOS)** for its kernel patch and [system settings](https://github.com/CachyOS/CachyOS-Settings).
* **[libcamera](https://libcamera.org)**, whose GPU software ISP processes the camera images.
* **[Mesa](https://mesa3d.org)** and the Turnip/freedreno developers, the Linux kernel, Debian, KDE, and Valve's Proton.

## Licences

Scripts and settings: GPL-3.0, see [LICENSE](LICENSE). Kernel patches: GPL-2.0. libcamera patch: LGPL-2.1 or later, shaders BSD-2-Clause. Mesa: MIT. Other software keeps its own licence.

The image contains **proprietary firmware** for the Qualcomm chip. Most comes from Debian's `non-free-firmware`.
The modem firmware that runs the Wi-Fi comes from ChromeOS by way of Velvet OS. It belongs to Qualcomm and is not covered by the licences above.
Steam and Chrome are not included; the scripts download them from Valve and Google.
