#!/bin/bash
# test-clean.sh (privileged container debian:forky/trixie; /d = dist): install, set up with a fake card, licence prompt, remove
set -u; export DEBIAN_FRONTEND=noninteractive; ok() { echo "ok   $*"; }; bad() { echo "FAIL $*"; }
cd /tmp; apt-get -qq update; apt-get -qq install -y --no-install-recommends /d/work/debs/*.deb systemd >/tmp/apt.log 2>&1 && ok "apt install" || { bad "apt install"; tail -15 /tmp/apt.log; }
for k in $(ls /usr/src | sed -n "s/^linux-headers-\(.*-amd64\)$/\1/p"); do dkms install -m mpss-modules -v 3.8.6 -k $k >/tmp/dkms.log 2>&1 || tail -5 /tmp/dkms.log; done; KO=$(find /lib/modules /usr/lib/modules -name "mic.ko*" | sort -u); [ -n "$KO" ] && ok "driver built:" $KO "($(modinfo -F vermagic $(echo $KO | cut -d" " -f1)))" || { bad "driver"; tail -5 /tmp/dkms.log; }
find -L /usr/bin /usr/sbin /usr/lib64 /usr/share/mpss /opt/intel -type l 2>/dev/null | sed 's/^/dangling: /'
for p in /usr/sbin/mpssd /usr/sbin/micctrl /usr/bin/micinfo /usr/bin/micsmc /usr/lib/phi-opencl/ocltest; do ldd $p | grep 'not found' && bad "libraries of $p"; done
# fake card
mount -t tmpfs t /sys/class; mkdir -p /sys/class/mic/mic0 /sys/class/mic/ctrl; echo ready > /sys/class/mic/mic0/state; echo x100 > /sys/class/mic/mic0/family; touch /sys/class/mic/mic0/virtblk_file
cp -r /fakesys/. /sys/class/mic/ 2>/dev/null; mkdir -p /usr/local/sbin; for c in modprobe systemctl; do printf '#!/bin/sh\necho "[%s $*]" >> /tmp/calls\n' $c > /usr/local/sbin/$c; chmod +x /usr/local/sbin/$c; done
ssh-keygen -q -t ed25519 -N '' -f /tmp/k -C 'a key with blanks'; mkdir "/tmp/a b"; cp /tmp/k.pub "/tmp/a b/k.pub"
phi-card setup --no-start --key "/tmp/a b/k.pub" --size 4G > /tmp/setup.log 2>&1 && ok "phi-card setup" || { bad "phi-card setup"; tail -20 /tmp/setup.log; }
tail -6 /etc/mpss/mic0.conf; cat /etc/systemd/system/mpss.service.d/phi-card.conf; ls -ls /var/lib/phi-card
mkdir /m /i; mount -o ro,noload,loop /var/lib/phi-card/mic0.img /m && { [ -x /m/usr/bin/coi_daemon ] && [ -L /m/etc/rc2.d/S01coi ] && ok "disk image"; stat -c '%U:%a %n' /m/usr/bin/su /m/root /m/etc/shadow; umount /m; }
N=$(stat -c %s /usr/lib/phi-card/knc-initrd.cpio.gz); tail -c +$((N+1)) /var/lib/phi-card/initrd.cpio.gz | zcat | (cd /i; cpio -idm --quiet); wc -l /i/knc-authorized_keys
phi-card setup --no-start >/tmp/s2.log 2>&1 && grep -q keeping /tmp/s2.log && [ "$(grep -c 'phi-card: Debian' /etc/mpss/mic0.conf)" = 1 ] && ok "second setup changes nothing twice" || bad "second setup"
phi-card status
phi-opencl-setup >/tmp/o 2>&1; [ $? = 3 ] && grep -q /var/lib/phi-opencl/opencl_runtime /tmp/o && ok "file missing: says where it goes" || bad "missing file"
echo x > /var/lib/phi-opencl/opencl_runtime_14.2_x64_4.5.0.8.tgz; phi-opencl-setup 2>&1 | grep -q 'not the right file' && ok "wrong file refused" || bad "checksum"
cp $OCL /var/lib/phi-opencl/; phi-opencl-setup </dev/null 2>&1 | grep -q 'by a person' && ok "no licence without a terminal" || bad "terminal check"
(sleep 4; echo no) | PAGER=cat script -qec phi-opencl-setup /dev/null | tail -1; [ ! -e /etc/OpenCL/vendors/intel64.icd ] && [ ! -e /opt/intel/opencl-1.2-4.5.0.8 ] && ok "licence refused: nothing installed" || bad "refusal"
(sleep 4; echo accept) | PAGER=cat script -qec phi-opencl-setup /dev/null | tail -2
diff -r /merged/lib64 /opt/intel/opencl-1.2-4.5.0.8/lib64 | grep -v 'libOpenCL.so' ; diff -r /merged/libmic /opt/intel/opencl-1.2-4.5.0.8/libmic && ok "runtime identical to the tested one" || bad "runtime differs"
ldd /opt/intel/opencl-1.2-4.5.0.8/lib64/{libintelocl,libmic_device}.so | grep 'not found' && bad "runtime libraries"
umount /sys/class; timeout 50 /usr/lib/phi-opencl/ocltest /usr/lib/phi-opencl/vadd.cl host; echo "host CPU through Intel's platform: rc $?"
apt-get -qq purge -y phi-opencl phi-card-debian mpss-host mpss-modules-dkms > /tmp/purge.log 2>&1 && ok "purge" || { bad purge; tail /tmp/purge.log; }
ls -d /opt/intel /etc/OpenCL/vendors/* /var/lib/phi-card /etc/systemd/system/mpss.service.d /etc/mpss/* 2>/dev/null | sed 's/^/left: /'
