#!/bin/sh
# build-rootfs.sh: assemble a Debian forky knc root filesystem image for the card.
# Run as root in a container that has the knc-aware dpkg/apt (snapshot of phi-rb):
#   docker run --rm --privileged -v ~/phi-debian/repo:/repo -v ~/phi-debian/out:/out \
#     -v ~/phi-debian/tools:/tools phi-rb-snap /tools/build-rootfs.sh [size]
# knc binaries are plain x86-64 code without SSE, so the chroot steps (dpkg,
# maintainer scripts) run natively on the PC. Output: /out/vda-debian.img (ext4).
set -eu
command -v mkfs.ext4 >/dev/null || { apt-get -qq update; apt-get -qq install -y e2fsprogs >/dev/null; }
SIZE=${1:-8G}
R=/build/root
A=/build/apt
rm -rf /build; mkdir -p $R $A/lists/partial $A/archives/partial $A/etc/sources.list.d $A/etc/preferences.d
mkdir -p $R/var/lib/dpkg; touch $R/var/lib/dpkg/status

cat > $A/apt.conf <<EOF
Dir::State "$A";
Dir::State::lists "$A/lists";
Dir::State::status "$R/var/lib/dpkg/status";
Dir::Cache "$A";
Dir::Cache::archives "$A/archives";
Dir::Etc "$A/etc";
Dir::Etc::trusted "/etc/apt/trusted.gpg";
Dir::Etc::trustedparts "/etc/apt/trusted.gpg.d";
Dir::Etc::sourcelist "$A/etc/sources.list";
Dir::Etc::sourceparts "$A/etc/sources.list.d";
Dir::Etc::preferencesparts "$A/etc/preferences.d";
APT::Architecture "knc";
APT::Architectures { "knc"; "amd64"; };
Acquire::Languages "none";
APT::Install-Recommends "false";
APT::Get::AllowUnauthenticated "true";
EOF
cat > $A/etc/sources.list <<EOF
deb [trusted=yes] file:/repo rebootstrap main
deb [signed-by=/usr/share/keyrings/debian-archive-keyring.gpg] http://deb.debian.org/debian forky main
EOF
# our knc builds win over anything of the same name from forky (arch:all there)
printf 'Package: *\nPin: origin ""\nPin-Priority: 1001\n' > $A/etc/preferences.d/repo
APT="apt-get -c $A/apt.conf -y"
$APT update

# Essential + required for knc (arch-specific ones exist only in our repo), plus boot bits
ess=$(apt-cache -c $A/apt.conf dumpavail | awk '/^Package:/{p=$2} /^Essential: yes/{print p} /^Priority: required/{print p}' | sort -u)
extra="sysvinit-core sysv-rc initscripts insserv startpar ifupdown iproute2 netbase procps kmod e2fsprogs less openssh-server openssh-client gpgv apt libtext-charwidth-perl gcc g++ make binutils libc6-dev xz-utils bzip2"
want=""
for p in $ess $extra; do
	if apt-cache -c $A/apt.conf show "$p:knc" >/dev/null 2>&1 || apt-cache -c $A/apt.conf show "$p:all" >/dev/null 2>&1; then
		want="$want $p"
	else
		echo "build-rootfs: not available, skipped: $p"
	fi
done
echo "build-rootfs: packages:$want"
# Resolve each wanted package (simulation); refuse any that pulls an amd64 binary
# (amd64 is only listed so apt reads forky's arch:all packages from binary-amd64).
: > /tmp/sel
got=""
for p in $want; do
	if ! $APT -s install "$p" > /tmp/sim 2>&1; then
		echo "build-rootfs: skipped (unmet dependencies): $p"; grep -m3 "Depends" /tmp/sim || true; continue
	fi
	if grep '^Inst ' /tmp/sim | grep -q '\[amd64\]'; then
		echo "build-rootfs: skipped (would need amd64 binaries): $p: $(grep '^Inst ' /tmp/sim | grep '\[amd64\]' | cut -d' ' -f2 | tr '\n' ' ')"; continue
	fi
	got="$got $p"
	grep '^Inst ' /tmp/sim | sed 's/^Inst \([^ ]*\) (\([^ ]*\) .*\[\([a-z0-9]*\)\].*/\1:\3=\2/' >> /tmp/sel
done
echo "build-rootfs: selected:$got"
sort -u /tmp/sel | sed 's/:knc:knc=/:knc=/; s/:all=/=/' > /tmp/sel2
(cd $A/archives && apt-get -c $A/apt.conf download $(cat /tmp/sel2))
ls $A/archives/*.deb | wc -l

# merged /usr first, then unpack everything (stage 1)
for d in bin sbin lib lib64; do mkdir -p $R/usr/$d; ln -sfn usr/$d $R/$d; done
for f in $A/archives/*.deb; do dpkg-deb --fsys-tarfile "$f" | tar -C $R -x --keep-directory-symlink; done

[ -e $R/usr/bin/sh ] || ln -s dash $R/usr/bin/sh
# stage 2: let the knc dpkg configure it natively in a chroot
mkdir -p $R/proc $R/sys $R/dev
mount -t proc proc $R/proc; mount -t sysfs sys $R/sys; mount --bind /dev $R/dev
trap 'umount $R/proc $R/sys $R/dev 2>/dev/null || true' EXIT
if [ -x $R/usr/bin/dpkg ]; then
mkdir -p $R/tmp/debs; cp $A/archives/*.deb $R/tmp/debs/
env -i PATH=/usr/sbin:/usr/bin DEBIAN_FRONTEND=noninteractive chroot $R \
	dpkg --force-depends --force-confnew --install /tmp/debs/base-passwd_*.deb /tmp/debs/base-files_*.deb || true
env -i PATH=/usr/sbin:/usr/bin DEBIAN_FRONTEND=noninteractive chroot $R \
	sh -c 'dpkg --force-depends --force-confnew --install /tmp/debs/*.deb; dpkg --configure -a --force-depends' || true
rm -rf $R/tmp/debs
else echo "build-rootfs: no knc dpkg yet: image is unpacked only (not configured)" | tee /out/vda-debian.audit.txt; fi
[ -x $R/usr/bin/dpkg ] && chroot $R dpkg --audit > /out/vda-debian.audit.txt 2>&1 || true

# our libstdc++-dev (built in the cross stage) keeps its arch headers in c++/17/<triplet>; the native g++ looks here
if [ -d $R/usr/include/c++/17/x86_64-linux-gnuknc ]; then mkdir -p $R/usr/include/x86_64-linux-gnuknc/c++; ln -sfn ../../c++/17/x86_64-linux-gnuknc $R/usr/include/x86_64-linux-gnuknc/c++/17; fi
# card configuration
echo knc-mic0 > $R/etc/hostname
printf '127.0.0.1\tlocalhost\n172.31.1.1\tknc-mic0\n172.31.1.254\thost\n' > $R/etc/hosts
printf '/dev/vda\t/\text4\tdefaults,noatime\t0\t1\nproc\t/proc\tproc\tdefaults\t0\t0\n' > $R/etc/fstab
printf '[options]\nbroken_system_clock = 1\n' > $R/etc/e2fsck.conf  # no RTC on the card
mkdir -p $R/etc/network
cat > $R/etc/network/interfaces <<'EOF'
# mic0 (virtual Ethernet to the host) is configured by the initramfs before
# switch_root; ifupdown only takes over lo.
auto lo
iface lo inet loopback
EOF
# console on hvc0 (host: /dev/ttyMIC0), root logs in without a password there
if [ -f $R/etc/inittab ]; then
	sed -i -e 's/^\([1-6]\):/#\1:/' $R/etc/inittab
	echo 'H0:2345:respawn:/sbin/agetty --autologin root --noclear hvc0 115200 vt100' >> $R/etc/inittab
fi
[ -f $R/etc/passwd ] || { printf 'root:x:0:0:root:/root:/bin/sh\n' > $R/etc/passwd; printf 'root:x:0:\n' > $R/etc/group; }
mkdir -p $R/root
# no personal data in the image: login keys come from the host at boot (initramfs -> /dev/knc-authorized_keys, RAM only)
mkdir -p $R/etc/ssh/sshd_config.d
echo 'AuthorizedKeysFile .ssh/authorized_keys /dev/knc-authorized_keys' > $R/etc/ssh/sshd_config.d/knc.conf
cat >> $R/etc/default/ssh <<'EOF'
# first boot: make this machine's own identity (sourced by /etc/init.d/ssh)
[ -s /etc/machine-id ] || systemd-machine-id-setup >/dev/null 2>&1 || true
[ -s /etc/ssh/ssh_host_ed25519_key ] || ssh-keygen -A >/dev/null
EOF
if [ -f $R/etc/shadow ]; then sed -i 's/^root:[^:]*:/root::/' $R/etc/shadow; else sed -i 's/^root:x:/root::/' $R/etc/passwd; fi
echo hvc0 >> $R/etc/securetty 2>/dev/null || true
# keep the initramfs-style rescue shell available
[ -x /tools/../build/initrd-bb/bin/busybox ] && cp /tools/../build/initrd-bb/bin/busybox $R/usr/local/sbin/busybox-knc || true
echo "Debian forky (knc) on Xeon Phi 31S1P - built $(date -u +%F)" > $R/etc/motd

# identity and build traces
rm -f $R/etc/ssh/ssh_host_*; : > $R/etc/machine-id; rm -f $R/var/lib/dbus/machine-id $R/var/lib/systemd/random-seed $R/root/.bash_history
rm -rf $R/root/.ssh $R/tmp/* $R/var/tmp/*; find $R/var/log -type f -delete
# image
umount $R/proc $R/sys $R/dev; trap - EXIT
rm -f /out/vda-debian.img; truncate -s $SIZE /out/vda-debian.img
mkfs.ext4 -q -F -L knc-debian -d $R /out/vda-debian.img
ls $A/archives/*.deb | sed "s|.*/||" > /out/vda-debian.packages.txt
du -sh $R; ls -ls /out/vda-debian.img
