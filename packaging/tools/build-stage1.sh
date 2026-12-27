#!/bin/sh
# Inside phi-tc:forky. /w = ~/phi-debian. Cross toolchain prefix /w/tc, sysroot /w/sysroot.
set -e
T=x86_64-linux-gnuknc; P=/w/tc; S=/w/sysroot; J=16
export PATH=$P/bin:$PATH
mkdir -p /w/build/binutils /w/build/gcc1 $S
if [ ! -x $P/bin/$T-as ]; then
  cd /w/build/binutils
  /w/src/binutils-2.47.50.20261212/configure --target=$T --prefix=$P --with-sysroot=$S \
    --disable-nls --disable-werror --disable-gdb --disable-gdbserver --disable-sim --disable-gprofng >/dev/null
  make -j$J >/w/build/binutils.log 2>&1 && make install >>/w/build/binutils.log 2>&1
  echo binutils-ok
fi
cd /w/build/gcc1
[ -f config.status ] || /w/src/gcc-16.2.0/configure --target=$T --prefix=$P --with-sysroot=$S \
  --without-headers --with-newlib --enable-languages=c --disable-shared --disable-threads \
  --disable-multilib --disable-libssp --disable-libgomp --disable-libquadmath --disable-libatomic \
  --disable-libsanitizer --disable-libitm --disable-libvtv --disable-nls --disable-bootstrap \
  --disable-decimal-float --with-glibc-version=2.43 >/dev/null
# The Debian dfsg tarball has no tm.texi docs; skip regenerating them.
mkdir -p gcc && echo timestamp > gcc/s-tm-texi
make -j$J all-gcc >/w/build/gcc1.log 2>&1
make -j$J all-target-libgcc >>/w/build/gcc1.log 2>&1
make install-gcc install-target-libgcc >>/w/build/gcc1.log 2>&1
echo gcc1-ok
