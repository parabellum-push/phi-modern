#!/bin/bash
# mkdebs.sh (root, container phi-build:trixie; /w = phi-debian, /x = folder with the tested deb4 packages): all host packages -> dist/work/debs
set -euo pipefail
V=1.0-1; MV=3.8.6-1+deb5; F=/w/dist; O=$F/work/debs; B=/build; rm -rf $B $O; mkdir -p $B $O
command -v curl >/dev/null && ls /usr/include/CL/cl.h >/dev/null 2>&1 || { apt-get -qq update; apt-get -qq install -y --no-install-recommends ocl-icd-opencl-dev opencl-c-headers >/dev/null; }
ctl() { d=$1; { cat; echo "Maintainer: Xeon Phi port <root@localhost>"; echo "Installed-Size: $(du -sk --exclude=DEBIAN $d | cut -f1)"; } > $d/DEBIAN/control.n
	# Description has to come last
	{ grep -vE '^(Description:| )' $d/DEBIAN/control.n; grep -E '^(Description:| )' $d/DEBIAN/control.n; } > $d/DEBIAN/control; rm $d/DEBIAN/control.n; }
pack() { chmod -R u+rwX,go+rX,go-w $1; (cd $1 && find . -type f ! -path './DEBIAN/*' -printf '%P\0' | sort -z | xargs -0 md5sum > DEBIAN/md5sums); dpkg-deb --root-owner-group -Z$3 -b $1 $O/$2; }

### Intel's MPSS as tested (deb4), without what OpenCL does not need: benchmarks (with a developer's environment in them), netperf (non-commercial licence), tutorials, Eclipse and gdb helpers
dpkg-deb -R /x/mpss-modules-dkms_3.8.6-1+deb4_all.deb $B/dkms; dpkg-deb -R /x/mpss-host_3.8.6-1+deb4_amd64.deb $B/host
cd $B/host
rm -rf usr/libexec/micperf usr/src/micperf usr/share/micperf usr/share/doc/micperf-3.8.6 usr/share/eclipse usr/share/info usr/bin/micp* usr/bin/net{perf,server} usr/share/man/man1/net* usr/bin/scif_* usr/bin/start_* usr/bin/mpm usr/share/doc/glibc2.12pkg-mpss-mpm usr/share/doc/intel-coi-3.8.6-1/tutorials usr/share/doc/myo/tutorials usr/share/doc/scif/tutorials
find . -xtype l -print; find usr -type d -empty -delete
sed -i "s/^Version: .*/Version: $MV/; s/^Maintainer: .*/Maintainer: Xeon Phi port <root@localhost>/; s/mpss-modules-dkms (= [^)]*)/mpss-modules-dkms (= $MV)/; s/^Installed-Size: .*/Installed-Size: $(du -sk --exclude=DEBIAN . | cut -f1)/" DEBIAN/control
sed -i "s/^Version: .*/Version: $MV/; s/^Maintainer: .*/Maintainer: Xeon Phi port <root@localhost>/" $B/dkms/DEBIAN/control
cat >> usr/share/doc/mpss-host/README.Debian <<X

Package for the OpenCL set (deb5): the programs are those of deb4. Left out: micperf, netperf, SCIF/COI/MYO
tutorials, the Eclipse plugin and the gdb helper scripts. mpss-sdk-k1om is not part of the set.
X
cat usr/share/doc/mpss-3.8.6/license.txt >/dev/null
pack $B/host mpss-host_${MV}_amd64.deb xz; pack $B/dkms mpss-modules-dkms_${MV}_all.deb xz

### card system
D=$B/card; cp -a $F/host $D; mkdir -p $D/usr/lib/phi-card
cp /w/build/kernel/arch/x86/boot/bzImage /w/build/kernel/System.map $D/usr/lib/phi-card/
cp $F/work/knc-initrd.cpio.gz $F/work/rootfs.tar.xz $D/usr/lib/phi-card/
cp $F/top/README.md $F/top/COPYRIGHT.md $F/work/packages.txt $D/usr/share/doc/phi-card-debian/
ctl $D <<X
Package: phi-card-debian
Version: $V
Architecture: amd64
Depends: mpss-host (>= 3.8.6-1+deb5), e2fsprogs, xz-utils, tar, cpio, gzip, openssh-client, systemd
Section: misc
Priority: optional
Description: Debian system for the Xeon Phi x100 card, with COI for OpenCL
 Linux 7.3.9 for Knights Corner, an initramfs with the card's drivers and a
 small Debian (forky, "knc" port) that Intel's mpssd boots on the card.
 Run "phi-card setup" after installing.
X
pack $D phi-card-debian_${V}_amd64.deb none

### OpenCL: installer for Intel's runtime, tests
D=$B/ocl; cp -a $F/opencl $D; L=$D/usr/lib/phi-opencl; X=$D/usr/share/doc/phi-opencl/examples; mkdir -p $L $X
S=/w/opencl/route-b; cp $S/{vadd,bench}.cl $L/; cp $S/{ocltest,bench}.c $S/{vadd,bench}.cl $X/
for p in ocltest bench; do (cd $S && gcc -O2 -w -ffile-prefix-map=$S=. -s -o $L/$p $p.c -lOpenCL -lm); done
cp $F/top/{README,COPYRIGHT}.md $D/usr/share/doc/phi-opencl/
ctl $D <<X
Package: phi-opencl
Version: $V
Architecture: amd64
Depends: mpss-host (>= 3.8.6-1+deb5), libc6 (>= 2.34), ocl-icd-libopencl1, libnuma1, libstdc++6, rpm2cpio, cpio
Recommends: phi-card-debian, clinfo
Section: misc
Priority: optional
Description: OpenCL 1.2 for the Xeon Phi x100 card: installer and tests
 Intel's OpenCL runtime 14.2 may not be passed on by others. This package
 installs it unmodified from the original file, which you provide, after
 showing Intel's licence ("phi-opencl-setup"). "phi-opencl-test" checks the card's results.
X
pack $D phi-opencl_${V}_amd64.deb xz
for f in $O/*.deb; do dpkg-deb -I $f | grep -E '^ (Package|Version|Depends|Installed)'; done; ls -l $O
$F/scan.sh $B | grep -vE '^/build/host/usr/(bin/miccheck|sbin/micctrl):' > $F/work/scan-debs.txt || true; echo "scan:"; cat $F/work/scan-debs.txt
