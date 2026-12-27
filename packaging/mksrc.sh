#!/bin/bash
# mksrc.sh: source archive for the GPL/LGPL parts -> dist/out/phi-opencl-1.0-source.tar
set -euo pipefail
P=~/phi-debian; N=phi-opencl-1.0-source; O=$P/dist/work/$N; rm -rf $O; mkdir -p $O/{kernel,card-drivers,initramfs,mpss-3.8.6,debian,packaging/tools}
cp $P/dl/linux-7.3.9.tar.xz $O/kernel/; cp $P/patches/linux/*.patch $O/kernel/; cp $P/build/kernel/.config $O/kernel/config; cp $P/kernel/*.config $O/kernel/
git -C $P/src/mpss-card archive --prefix=mpss-card/ HEAD | gzip -9n > $O/card-drivers/mpss-card.tar.gz
cp $P/dl/busybox/busybox-1.37.0.tar.bz2 $O/initramfs/; cp $P/build/busybox/.config $O/initramfs/busybox.config; cp $P/initramfs/{init,inittab} $P/tests/knc-init.c $O/initramfs/
sed -i 's/(knc-time.socket.*)/(phi-card-time.socket)/' $O/initramfs/init
for f in mpss-coi libscif mpss-daemon mpss-micmgmt mpss-myo mpss-micdaemon miccheck-bin mpss-modules gen-symver-map mpss-metadata poky-patches; do cp $P/dl/mpss-3.8.6/src/$f-3.8.6.tar.bz2 $O/mpss-3.8.6/; done
cp $P/dl/mpss-3.8.6/src/{glibc-2.14.1,gcc-5.1.1,linux-2.6.38}+mpss3.8.6.tar.bz2 $P/dl/mpss-3.8.6/src/poky-3bf8069.tar.bz2 $O/mpss-3.8.6/
cp $P/dist/src/debian/* $O/debian/
B=$P/rebootstrap; U=$(git -C $B rev-parse HEAD); mkdir $O/debian/rebootstrap
git -C $B archive --prefix=rebootstrap/ $U | gzip -9n > $O/debian/rebootstrap/rebootstrap-$U.tar.gz; git -C $B diff $U -- bootstrap.sh > $O/debian/rebootstrap/bootstrap-knc.patch; cp -r $B/knc $O/debian/rebootstrap/
cp $P/dist/{*.sh,top/*.md} $O/packaging/; cp -r $P/dist/{card,host,opencl,top} $O/packaging/; cp $P/opencl/route-b/{bench,ocltest}.c $P/opencl/route-b/{bench,vadd}.cl $O/packaging/
cp ~/xeonphi/pkg/build-debs.sh $O/packaging/; cp -r ~/xeonphi/pkg/files $O/packaging/mpss-files
cp $P/tools/{build-kernel,build-cardmods,build-initrd,build-stage1,build-stage2,build-glibc,build-rootfs,build-one,scan-debs}.sh $P/tools/scan-allow.txt $P/docker/Dockerfile $O/packaging/tools/
cat > $O/README <<X
Source of the GPL and LGPL parts of phi-opencl 1.0
kernel/        Linux 7.3.9, patches 0001-0011 (git am, in this order), config. Build: packaging/tools/build-kernel.sh
card-drivers/  drivers in the card's initramfs (Intel's mpss-modules ported to 7.3.9, new: virtio/knc_vblk.c). The host driver's source is in its package.
initramfs/     BusyBox 1.37.0 with its configuration, init script. Build: packaging/tools/build-initrd.sh
debian/        Debian source packages of everything on the card's disk; rebootstrap/ holds the changes for Knights Corner
               (knc/*.diff for gcc, glibc, binutils, libffi; bootstrap-knc.patch for all other packages and the build order)
mpss-3.8.6/    Intel's source archives for COI, MYO, libscif, mpssd, micmgmt, k1om glibc and libgcc/libstdc++, Intel's card kernel and poky
packaging/     scripts that make the packages: mkrootfs.sh, mkdebs.sh, mksrc.sh, release.sh; tools/ = scripts for the parts
The scripts were written for one work folder, mounted as /w in Debian containers; paths may need changes.
X
# neutral mail headers: no names, no time zone
find $O/kernel $O/debian/rebootstrap -name '*.patch' -print0 | xargs -0 -r sed -i -E 's/^From: .* <[a-z]+@localhost>$/From: Xeon Phi port <root@localhost>/; s/^(Date: .*) \+0900$/\1 +0000/'
sed -i -E '/^(---|\+\+\+) /{s/\t1970-01-01 .*/\t1970-01-01 00:00:00.000000000 +0000/;t;s/\t20[0-9]{2}-.*//}' $O/debian/rebootstrap/knc/*.diff
echo $O; du -sh $O
