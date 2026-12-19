#!/bin/bash
# In the container: mount this folder at /m with the mesa-26.3.2 source at /m/src. Result: /m/out/libvulkan_freedreno.so
set -eo pipefail; cd /m/src
meson setup /m/build . --cross-file /m/cross.ini --buildtype=release -Db_ndebug=true -Dvulkan-drivers=freedreno -Dgallium-drivers= -Dplatforms=x11,wayland -Dfreedreno-kmds=msm -Dopengl=false -Dgles1=disabled -Dgles2=disabled -Dglx=disabled -Degl=disabled -Dgbm=disabled -Dllvm=disabled -Dvalgrind=disabled -Dlibunwind=disabled -Dtools= -Dbuild-tests=false
ninja -j4 -C /m/build src/freedreno/vulkan/libvulkan_freedreno.so
mkdir -p /m/out; aarch64-linux-gnu-strip -o /m/out/libvulkan_freedreno.so /m/build/src/freedreno/vulkan/libvulkan_freedreno.so
