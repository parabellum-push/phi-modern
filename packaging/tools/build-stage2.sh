#!/bin/sh
# Stage-2 cross gcc (C, C++) against the knc glibc in /w/sysroot. Installs into /w/tc.
set -e
T=x86_64-linux-gnuknc; P=/w/tc; S=/w/sysroot; J=16
export PATH=$P/bin:$PATH
mkdir -p /w/build/gcc2 && cd /w/build/gcc2
[ -f config.status ] || /w/src/gcc-16.2.0/configure --target=$T --prefix=$P --with-sysroot=$S \
  --enable-languages=c,c++ --enable-shared --enable-threads=posix --disable-multilib \
  --disable-libsanitizer --disable-libitm --disable-libvtv --disable-nls --disable-bootstrap \
  --enable-__cxa_atexit --enable-libstdcxx-time=yes --enable-clocale=gnu \
  --with-glibc-version=2.43 --disable-werror > /w/build/gcc2-configure.log 2>&1
mkdir -p gcc && echo timestamp > gcc/s-tm-texi
make -j$J -o s-tm-texi > /w/build/gcc2.log 2>&1
make -o s-tm-texi install >> /w/build/gcc2.log 2>&1
# runtime libs into the sysroot for the card
cp -a $P/$T/lib64/libgcc_s.so* $P/$T/lib64/libstdc++.so* $P/$T/lib64/libatomic.so* $P/$T/lib64/libgomp.so* $S/lib/ 2>/dev/null || \
cp -a $P/$T/lib/libgcc_s.so* $P/$T/lib/libstdc++.so* $P/$T/lib/libatomic.so* $P/$T/lib/libgomp.so* $S/lib/
echo gcc2-ok
