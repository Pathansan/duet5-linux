set -eo pipefail
cd /k/src; export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
make -j"$(nproc)" Image dtbs modules > /k/build.log 2>&1 || { grep -nE 'error|Error' /k/build.log | head -20; tail -20 /k/build.log; exit 1; }
K=$(make -s kernelrelease); O=/k/out; rm -rf $O; mkdir -p $O/boot/dtb-$K
make -s INSTALL_MOD_PATH=$O modules_install >> /k/build.log 2>&1; rm -f $O/lib/modules/$K/{build,source}
cp arch/arm64/boot/Image $O/boot/Image-$K; cp .config $O/boot/config-$K; cp System.map $O/boot/System.map-$K
cp arch/arm64/boot/dts/qcom/sc7180-trogdor*.dtb $O/boot/dtb-$K/
echo -n "console=tty1 rootwait ro fsck.fix=yes fsck.repair=yes net.ifnames=0 noresume apparmor=0 quiet splash" > $O/boot/cmdline-$K
tar czf /k/$K.tar.gz -C $O boot lib
echo "DONE $K"; ls -l /k/$K.tar.gz $O/boot; ls $O/boot/dtb-$K | grep homestar; echo "modules $(find $O/lib/modules -name '*.ko*' | wc -l) (Velvet 1391)"; echo "warnings $(grep -c 'warning:' /k/build.log || true)"; grep -cE 'bore|ntsync' $O/boot/System.map-$K
