#!/bin/bash
# Run inside the build container with this folder mounted at /k and linux-7.3.9 unpacked at /k/src
set -e
cd /k/src
patch -p1 --dry-run -f < /k/patches/duet5-7.3.9.patch >/dev/null
patch -p1 < /k/patches/duet5-7.3.9.patch
# Ensure kernel/sched/bore.c is actually built (missing from duet5-7.3.9.patch Makefile hunk)
grep -q 'bore\.o' kernel/sched/Makefile || echo 'obj-$(CONFIG_SCHED_BORE) += bore.o' >> kernel/sched/Makefile
for p in /k/patches/camera/*.patch; do
  echo "== Applying $(basename "$p")"
  patch -p1 --batch --forward -F3 < "$p" || { echo "FAILED: $p"; exit 1; }
done
cp /k/config-7.3.9-duet5-bore .config
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig
