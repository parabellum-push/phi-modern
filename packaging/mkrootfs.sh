#!/bin/bash
# mkrootfs.sh (root, privileged container; /w = phi-debian): slim card system -> dist/work/rootfs.tar.xz
# Start: out/vda-debian.img (clean, 2026-12-23). Compilers out, current runtime libraries and COI in, traces removed.
set -euo pipefail
R=/build/root; W=/w/dist/work; mkdir -p /m $R $W
mount -o ro,noload,loop /w/out/vda-debian.img /m; cp -a /m/. $R/; umount /m; rm -rf $R/lost+found
P=/w/repo/pool/main; mkdir -p $R/tmp/d
cp $P/g/gcc-17/{gcc-17-base,libgcc-s1,libstdc++6}_*+knc2_knc.deb $R/tmp/d/
[ -z "${LIBC:-}" ] || cp $P/g/glibc/{libc6,libc-bin}_${LIBC}_knc.deb $R/tmp/d/
rm -rf /build/coi; cp -a /w/dist/card/coi /build/coi; cp -a /w/opencl/k1om-bundle/usr/bin /build/coi/usr/; mkdir -p /build/coi/usr/lib64
cp -a /w/opencl/k1om-bundle/{lib64,usr/lib64}/. /build/coi/usr/lib64/
cat > /build/coi/DEBIAN/control <<X
Package: coi-k1om
Version: 3.8.6-1
Architecture: knc
Maintainer: Xeon Phi port <root@localhost>
Depends: passwd, sysvinit-utils
Section: misc
Priority: optional
Description: Intel COI daemon and k1om libraries for the Xeon Phi card
 Lets the host start programs on the card. Intel's OpenCL runtime needs it.
X
dpkg-deb --root-owner-group -Zxz -b /build/coi $R/tmp/d/coi-k1om_3.8.6-1_knc.deb
mount -t proc proc $R/proc; mount -t sysfs sys $R/sys; mount --bind /dev $R/dev
trap 'umount $R/proc $R/sys $R/dev 2>/dev/null || true' EXIT
c() { env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin DEBIAN_FRONTEND=noninteractive HOME=/root chroot $R "$@"; }
c dpkg-query -W -f '${Package}\n' | grep -E '^(g\+\+|gcc|cpp|binutils|make|lib(gcc|stdc\+\+)-17-dev|libc6-dev|libc-dev-bin|linux-libc-dev|libbinutils|libctf|libsframe|libcc1|libisl|libmpc|libgprofng|libgomp|libatomic)' | grep -v '^gcc-17-base$' > /build/purge
echo "purged: $(tr '\n' ' ' < /build/purge)"
c dpkg --purge $(cat /build/purge)
c sh -c 'dpkg --install /tmp/d/*.deb'
c dpkg --audit | tee $W/audit.txt; c dpkg -C
c ldconfig; c dpkg-query -W -f '${Package} ${Version} ${Architecture}\n' > $W/packages.txt
c dpkg-query -W -f '${source:Package} ${source:Version}\n' | sort -u > $W/sources.txt
c sh -c 'ls -l /etc/rc2.d | grep coi; id micuser; ls -l /usr/lib64'
umount $R/proc $R/sys $R/dev; trap - EXIT
echo "Debian forky (knc) on Xeon Phi x100" > $R/etc/motd
# nothing that belongs to one machine or person, and nothing that changes from build to build
rm -rf $R/tmp/* $R/var/tmp/* $R/root/.ssh $R/root/.bash_history $R/var/cache/apt/*.bin $R/var/lib/apt/lists/* $R/var/cache/ldconfig/aux-cache $R/var/cache/debconf/*-old $R/usr/include/x86_64-linux-gnuknc/c++
rm -f $R/etc/ssh/ssh_host_* $R/var/lib/systemd/random-seed $R/var/lib/dbus/machine-id $R/etc/*- $R/var/lib/dpkg/*-old; : > $R/etc/machine-id
find $R/var/log -type f -delete
find $R/usr/share/locale -mindepth 1 -maxdepth 1 -type d -exec rm -rf {} +; find $R/usr/share/man -mindepth 1 -maxdepth 1 -type d ! -name 'man*' -exec rm -rf {} +
/w/dist/scan.sh $R > $W/scan-rootfs.txt || true
du -sh $R; tar --numeric-owner --sort=name -C $R -cf - . | xz -T8 -6 > $W/rootfs.tar.xz
ls -l $W/rootfs.tar.xz; cat $W/scan-rootfs.txt
