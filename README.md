# Debian 13 + KDE Plasma for the Lenovo Chromebook Duet 5 (homestar, SC7180)

Slim Debian 13 "trixie" with Plasma 6, a newer kernel and working Steam (ARM64).
Made and used on a **homestar rev3, 4 GB RAM**. Based on the hardware work of [Velvet OS](https://github.com/velvet-os).

## What is here

| Folder | Contents |
|---|---|
| `kernel/` | Linux 7.3.9 patch (BORE scheduler, quieter battery log), config and build files |
| `mesa/` | Build files for the Mesa 26.3.2 Vulkan driver (Turnip only) |
| `steam/` | Steam launcher with the two graphics fixes below |
| `audio/` | Speaker/microphone profile for homestar, from Velvet OS |
| `install/` | Scripts that build the system on a USB drive, install it, and update the kernel |

The compiled kernel and driver are attached to the release.

## Megabonk / DXVK on the Adreno 618

Measured on the game's main menu at 1280x720 without vsync:

| Mesa | `tu_override_uncached_as_cache_coherent` | Result |
|---|---|---|
| 25.0.7, 25.1.9 | not supported | 45 fps |
| 25.2.8, 25.3.6, 26.1.6 | n/a | GPU hang after about 13 s |
| 26.2.8, 26.3.2 | `true` (set by Proton's FEX) | 27-29 fps |
| 26.3.2 | `false` | 38-41 fps, less steady |

* **Hang:** starts with Mesa commit `13e6dfb45f0` (EARLY_Z_LATE_Z without LRZ). Worked around by `a70d2af590d`, first released in 26.2.
* **Slowdown:** Proton 11's FEX sets `tu_override_uncached_as_cache_coherent=true`, which Mesa understands since `103887766cb`. It costs about a third of the fps here. `steam/steam` turns it off.
* **Black picture in fullscreen:** seen on X11 when KWin suspends compositing. Fixed with `WindowsBlockCompositing=false` in `kwinrc`, at about 2% fps. The underlying cause was not found.

## Updating the kernel

    sudo ./install/30-kernel-update.sh 7.3.9-duet5-bore.tar.gz test   # boots it once
    sudo ./install/30-kernel-update.sh 7.3.9-duet5-bore.tar.gz keep   # after a good test

Slot A is never written. If the test kernel fails, hold the power button and start again.
Expects the three-partition layout made by `20-install-internal.sh`.

## Building

* **Kernel:** build `kernel/Containerfile`, unpack linux-7.3.9 from kernel.org to `kernel/src`, mount `kernel/` at `/k`, then run `prep.sh` and `build.sh`.
* **Mesa:** build `mesa/Containerfile`, unpack mesa-26.3.2 to `mesa/src`, mount `mesa/` at `/m`, then run `build.sh`.

## Before using the install scripts

* **They erase drives.** Read them first. `10-usb-build.sh` only accepts one specific USB drive model and size; change that check for yours.
* They run on a Duet 5 that already has Velvet OS on partition 4. They copy its firmware, modem files, Wi-Fi settings, desktop settings and Steam app. None of those are included here.
* They expect this repository at `/home/duet/duet5`, the user name `duet`, and the kernel archive in the repository's top folder.
* The versions here were cleaned up and updated after the real install, and **have not been run again since**.

## Known gaps

* Sleep has not been tested.
* 7.3.9 prints `Mx Level 416 not found in the RPMh list` at start. No effect noticed so far.

## Licences

The kernel patch is GPL-2.0 (BORE by Masahito Suzuki, CachyOS version by Peter Jung). Mesa is MIT. The audio profile belongs to its Velvet OS authors.
