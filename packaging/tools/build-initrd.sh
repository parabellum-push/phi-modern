#!/bin/sh
# Run in phi-tc:forky: busybox initramfs with MPSS card modules -> /w/out/knc-initrd.cpio.gz
set -e
R=/w/build/initrd-bb
rm -rf $R; mkdir -p $R/bin $R/sbin $R/usr/bin $R/usr/sbin $R/lib/modules $R/etc $R/proc $R/sys $R/dev
cp /w/build/busybox/busybox $R/bin/busybox
/w/build/busybox/busybox --list-full 2>/dev/null > /dev/null || true
for a in $(cd /w/build/busybox && ./busybox --list-full 2>/dev/null || cat /w/build/busybox/busybox.links); do
	[ "$a" = bin/busybox ] && continue
	mkdir -p $R/$(dirname $a); ln -sf /bin/busybox $R/$a
done
cp /w/initramfs/init $R/init; cp /w/initramfs/inittab $R/etc/inittab
cp /w/src/mpss-card/*/*.ko $R/lib/modules/
/w/tc/bin/x86_64-linux-gnuknc-strip --strip-debug $R/lib/modules/*.ko
# parameter names per module, so /init passes each module only its own options
for m in $R/lib/modules/*.ko; do
	/w/tc/bin/x86_64-linux-gnuknc-objcopy -O binary -j .modinfo $m /dev/stdout | tr '\0' '\n' |
		sed -n 's/^parmtype=\([^:]*\):.*/\1/p' > ${m%.ko}.params
done
cp /w/tests/knc-init $R/bin/knc-selftest
cd $R && find . | cpio -o -H newc --owner=0:0 2>/dev/null | gzip -9 > /w/out/knc-initrd.cpio.gz
ls -l /w/out/knc-initrd.cpio.gz
