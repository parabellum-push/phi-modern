#!/bin/sh
# Inside phi-tc:forky as the user. Builds glibc for x86_64-linux-gnuknc into /w/sysroot.
set -e
T=x86_64-linux-gnuknc; S=/w/sysroot; J=16
export PATH=/w/tc/bin:$PATH
# Linux UAPI headers (Debian forky linux-libc-dev 7.3.9; x86_64 asm is ours too)
if [ ! -d $S/usr/include/linux ]; then
  mkdir -p $S/usr/include
  cp -rL /usr/include/linux /usr/include/asm-generic /usr/include/mtd /usr/include/rdma \
        /usr/include/sound /usr/include/video /usr/include/xen /usr/include/drm /usr/include/misc $S/usr/include/ 2>/dev/null || true
  cp -rL /usr/include/x86_64-linux-gnu/asm $S/usr/include/asm
fi
mkdir -p /w/build/glibc && cd /w/build/glibc
[ -f config.status ] || CXX=$T-g++ /w/src/glibc-2.43/configure --host=$T --build=x86_64-linux-gnu --prefix=/usr \
  --with-headers=$S/usr/include --disable-multi-arch --disable-mathvec --disable-werror \
  --disable-profile --disable-nscd --without-selinux --enable-kernel=3.2 \
  libc_cv_slibdir=/lib libc_cv_rtlddir=/lib > /w/build/glibc-configure.log 2>&1
make -j$J > /w/build/glibc-make.log 2>&1
make install_root=$S install > /w/build/glibc-install.log 2>&1
echo glibc-ok
