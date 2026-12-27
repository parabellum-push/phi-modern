#!/bin/sh
# Inside phi-tc:forky as the user: build the KNC card kernel.
# Usage: build-kernel.sh [olddefconfig|config|image]  (default: image)
set -e
export PATH=/w/tc/bin:$PATH
K=/w/src/kernel/linux-7.3.9; O=/w/build/kernel; J=16
M="make -C $K O=$O ARCH=x86_64 CROSS_COMPILE=x86_64-linux-gnuknc- -j$J"
mkdir -p $O
case "${1:-image}" in
config)
  $M allnoconfig > /dev/null
  $K/scripts/kconfig/merge_config.sh -m -O $O $O/.config /w/kernel/knc.config /w/kernel/knc-debian.config > /w/build/kernel-merge.log
  $M olddefconfig > /dev/null
  echo config-ok ;;
image)
  $M bzImage modules > /w/build/kernel-make.log 2>&1 && echo image-ok || { tail -30 /w/build/kernel-make.log; exit 1; } ;;
esac
