#!/bin/bash
# Builds libcamera 0.7.1 with the Duet 5 camera changes. Run on arm64 Debian 13, result: libcamera-0.7.1-duet5-af.tar.gz
# Needs: git g++ meson ninja-build pkg-config libyaml-dev python3-yaml python3-ply python3-jinja2 openssl
#        libgnutls28-dev libudev-dev libegl-dev libgles-dev libgbm-dev/trixie-backports libdrm-dev libevent-dev
# Install: sudo tar xzf libcamera-0.7.1-duet5-af.tar.gz -C / --no-same-owner && sudo ldconfig
# It lives in /usr/local, next to Debian's libcamera 0.7 from backports, and takes precedence over it.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"; rm -rf src stage
git clone -q --depth 1 -b v0.7.1 https://git.libcamera.org/libcamera/libcamera.git src
git -C src apply --index ../duet5-0.7.1.patch
meson setup src/build src --prefix=/usr/local --libdir=lib/aarch64-linux-gnu --buildtype=release \
  -Dpipelines=simple,uvcvideo -Dipas=simple -Dsoftisp-gpu=enabled -Dcam=enabled -Dqcam=disabled -Dgstreamer=disabled \
  -Dv4l2=disabled -Dpycamera=disabled -Ddocumentation=disabled -Dtracing=disabled -Dlc-compliance=disabled -Dtest=false
ninja -C src/build
DESTDIR=$PWD/stage meson install -C src/build --strip --no-rebuild --tags runtime
tar czf libcamera-0.7.1-duet5-af.tar.gz --owner=0 --group=0 --mode="u+rwX,go+rX,go-w" -C stage usr
