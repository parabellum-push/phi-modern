#!/bin/bash
# release.sh: dist/work -> dist/out/phi-opencl-1.0.tar and phi-opencl-1.0-source.tar, then unpack everything again and scan it
set -euo pipefail
cd "$(dirname "$0")"; N=phi-opencl-1.0; W=$PWD/work/$N; rm -rf $W work/check; mkdir -p $W/{debs,licenses} work/check out
cp work/debs/*.deb $W/debs/; cp top/{README.md,COPYRIGHT.md,install.sh} $W/
cp ~/xeonphi/root386/usr/share/doc/mpss-3.8.6/license.txt $W/licenses/intel-mpss-3.8.6.txt; cp ~/phi-debian/src/kernel/linux-7.3.9/COPYING $W/licenses/linux-COPYING
tar -xJOf ~/phi-debian/dl/linux-7.3.9.tar.xz linux-7.3.9/LICENSES/preferred/GPL-2.0 > $W/licenses/GPL-2.0.txt
(cd $W && find . -type f ! -name SHA256SUMS -printf '%P\n' | LC_ALL=C sort | xargs sha256sum > SHA256SUMS)
(cd work/$N-source && find . -type f ! -name SHA256SUMS -printf '%P\n' | LC_ALL=C sort | xargs -d '\n' sha256sum > SHA256SUMS)
T="--sort=name --owner=0 --group=0 --numeric-owner --mode=u+rwX,go+rX,go-w"
tar $T -C work -cf out/$N.tar $N & tar $T -C work -cf out/$N-source.tar $N-source & wait
# check what is really in the files: unpack all levels
C=$PWD/work/check; tar -xf out/$N.tar -C $C
for d in $C/$N/debs/*.deb; do mkdir $d.d; dpkg-deb -R $d $d.d; done
K=$(ls -d $C/$N/debs/phi-card*.d)/usr/lib/phi-card; mkdir $K/r $K/i
tar -xJf $K/rootfs.tar.xz -C $K/r --exclude='./dev/*' 2>/dev/null || true; (cd $K/i && zcat ../knc-initrd.cpio.gz | cpio -idm --quiet 2>/dev/null || true)
mkdir $C/src; tar -xf out/$N-source.tar -C $C/src --no-wildcards-match-slash --exclude='*/mpss-3.8.6/*' --exclude='*/debian/*.*' --exclude='*/kernel/linux-7*'
for t in $C/src/*/card-drivers/*.gz $C/src/*/debian/rebootstrap/*.gz; do mkdir $t.d; tar -xzf $t -C $t.d; done
ls $C/$N/debs/phi-card*.d/usr/lib/phi-card/r | tr '\n' ' '; echo
./scan.sh $C > work/scan-release.txt || true; echo "private strings found: $(wc -l < work/scan-release.txt)"; head -20 work/scan-release.txt
echo "Intel OpenCL runtime files: $(find $C -name 'libintelocl*' -o -name 'mic_server' -o -name 'libOclCpu*' | wc -l)"; ls -l out
