#!/bin/bash
# Run inside the build container with this folder mounted at /k and linux-7.3.9 unpacked at /k/src
set -e
cd /k/src; patch -p1 --dry-run -f < /k/patches/duet5-7.3.9.patch >/dev/null; patch -p1 < /k/patches/duet5-7.3.9.patch
cp /k/config-7.3.9-duet5-bore .config; make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig
