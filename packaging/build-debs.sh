#!/bin/sh
# Build Debian packages for Intel MPSS 3.8.6 (Xeon Phi Knights Corner host side).
#
#   mpss-modules-dkms  - ported mic.ko source, built by DKMS for each kernel
#   mpss-host          - Intel's 3.8.6 binaries (mpssd, micctrl, micinfo, micsmc,
#                        micflash, libscif, COI, MYO, card boot images, flash
#                        images) plus systemd/udev/NM glue for Debian
#   mpss-sdk-k1om      - k1om cross toolchain + card sysroot (/opt/mpss/3.8.6)
#
# Run inside a Debian container: sh build-debs.sh <root386> <mpss-modules> <files> <out>
set -eu
ROOT=$1; MOD=$2; FILES=$3; OUT=$4
VER=3.8.6-1+deb4
W=$(mktemp -d)
mkdir -p "$OUT"

ctl() { # dir name arch depends recommends description...
	d=$1; n=$2; a=$3; dep=$4; rec=$5; shift 5
	mkdir -p "$d/DEBIAN"
	size=$(du -sk --exclude=DEBIAN "$d" | cut -f1)
	{
		echo "Package: $n"
		echo "Version: $VER"
		echo "Architecture: $a"
		echo "Maintainer: local build <root@localhost>"
		echo "Installed-Size: $size"
		[ -n "$dep" ] && echo "Depends: $dep"
		[ -n "$rec" ] && echo "Recommends: $rec"
		echo "Section: misc"
		echo "Priority: optional"
		echo "Homepage: https://www.intel.com/ (MPSS 3.8.6, end of life)"
		echo "Description: $*"
	} > "$d/DEBIAN/control"
}

########## mpss-modules-dkms
D=$W/dkms; S=$D/usr/src/mpss-modules-3.8.6
mkdir -p "$S" "$D/etc/modprobe.d" "$D/usr/lib/udev/rules.d"
( cd "$MOD" && tar cf - --exclude=.git --exclude='*.o' --exclude='*.ko' --exclude='*.cmd' . ) | tar xf - -C "$S"
cp "$FILES/dkms.conf" "$S/dkms.conf"
cp "$FILES/mic.modprobe.conf" "$D/etc/modprobe.d/mic.conf"
cp "$FILES/60-mpss.rules" "$D/usr/lib/udev/rules.d/60-mpss.rules"
ctl "$D" mpss-modules-dkms all "dkms, linux-headers-amd64 | linux-headers-generic, make, gcc" "" \
"Intel Xeon Phi (Knights Corner) host driver mic.ko, DKMS source
 MPSS 3.8.6 mpss-modules ported to Linux 6.12 (Debian 13) and 7.x (Debian 14)."
echo /etc/modprobe.d/mic.conf > "$D/DEBIAN/conffiles"
cat > "$D/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = configure ]; then
	dkms add -m mpss-modules -v 3.8.6 >/dev/null 2>&1 || true
	dkms autoinstall || dkms install -m mpss-modules -v 3.8.6 || true
	udevadm control --reload 2>/dev/null || true
fi
EOF
cat > "$D/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = remove ] || [ "$1" = upgrade ]; then
	dkms remove -m mpss-modules -v 3.8.6 --all >/dev/null 2>&1 || true
fi
EOF
chmod 755 "$D/DEBIAN/postinst" "$D/DEBIAN/prerm"
dpkg-deb --root-owner-group -Zxz -b "$D" "$OUT/mpss-modules-dkms_${VER}_all.deb"

########## mpss-host
D=$W/host
mkdir -p "$D"
( cd "$ROOT" && tar cf - --exclude=./opt/mpss --exclude=./usr/linux-k1om-4.7 . ) | tar xf - -C "$D"
# Intel's RHEL/SUSE init scripts and units are replaced by native systemd units
rm -f "$D"/etc/mpss/mpss.redhat "$D"/etc/mpss/mpss.suse "$D"/etc/mpss/mpss.service \
      "$D"/etc/mpss/micras.redhat "$D"/etc/mpss/micras.suse "$D"/etc/mpss/micras.service
mkdir -p "$D/usr/lib/systemd/system" "$D/usr/lib/mpss" "$D/etc/ld.so.conf.d" \
	"$D/usr/lib/NetworkManager/conf.d" "$D/etc/ssh/ssh_config.d" "$D/usr/share/doc/mpss-host"
cp "$FILES/mpss.service" "$FILES/micras.service" "$FILES/mpss-net@.service" "$D/usr/lib/systemd/system/"
install -m755 "$FILES/mpss-prestart" "$FILES/mpss-hostnet" "$FILES/mpss-wait-online" "$D/usr/lib/mpss/"
# Files added to every card image by mpss-prestart (via CommonDir).  The card
# image lacks sftp-server, which OpenSSH 9+ scp needs; this one is Intel's own
# k1om build from openssh-sftp-server-7.4p1-r3.k1om.rpm.
cp -a "$FILES/card" "$D/usr/lib/mpss/card"
cp "$FILES/mpss.ld.so.conf" "$D/etc/ld.so.conf.d/mpss.conf"
cp "$FILES/90-mpss-unmanaged.conf" "$D/usr/lib/NetworkManager/conf.d/"
cp "$FILES/mpss-mic.ssh_config" "$D/etc/ssh/ssh_config.d/mpss-mic.conf"
cp "$FILES/README.Debian" "$D/usr/share/doc/mpss-host/"
ctl "$D" mpss-host amd64 \
	"mpss-modules-dkms (= $VER), libc6, libstdc++6, kmod, iproute2, cpio, gzip, openssh-client, procps" \
	"bridge-utils" \
"Intel Manycore Platform Software Stack 3.8.6 - Xeon Phi host tools
 Intel's binaries for the Knights Corner coprocessor (mpssd, micctrl, micinfo,
 micsmc, micflash, micrasd, libscif, COI, MYO, card boot and flash images)
 repackaged for Debian 13/14, with native systemd units."
( cd "$D" && find etc -type f ! -path 'etc/ld.so.conf.d/*' | sed 's|^|/|' ) > "$D/DEBIAN/conffiles"
echo /etc/ld.so.conf.d/mpss.conf >> "$D/DEBIAN/conffiles"
cat > "$D/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = configure ]; then
	ldconfig
	mkdir -p /etc/network /var/mpss /var/crash/mic
	systemctl daemon-reload 2>/dev/null || true
	udevadm control --reload 2>/dev/null || true
	# deb4 moved micras from multi-user.target to mpss.service; move an
	# existing enablement so boot does not wait for the cards.
	if [ -L /etc/systemd/system/multi-user.target.wants/micras.service ]; then
		systemctl reenable micras.service 2>/dev/null || true
	fi
	echo "mpss-host: next steps are in /usr/share/doc/mpss-host/README.Debian"
fi
EOF
cat > "$D/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
[ "$1" = remove ] || [ "$1" = purge ] && ldconfig || true
systemctl daemon-reload 2>/dev/null || true
EOF
chmod 755 "$D/DEBIAN/postinst" "$D/DEBIAN/postrm"
dpkg-deb --root-owner-group -Zxz -b "$D" "$OUT/mpss-host_${VER}_amd64.deb"

########## mpss-sdk-k1om
D=$W/sdk
mkdir -p "$D/opt" "$D/usr"
cp -a "$ROOT/opt/mpss" "$D/opt/"
cp -a "$ROOT/usr/linux-k1om-4.7" "$D/usr/"
ln -s 3.8.6 "$D/opt/mpss/x100"
ctl "$D" mpss-sdk-k1om amd64 "libc6" "" \
"Intel MPSS 3.8.6 k1om cross toolchain and card sysroot
 GCC 5.1.1 targeting the Xeon Phi (Knights Corner) card OS, with the card
 sysroot, in /opt/mpss/3.8.6.  Source environment-setup-k1om-mpss-linux."
dpkg-deb --root-owner-group -Zxz -b "$D" "$OUT/mpss-sdk-k1om_${VER}_amd64.deb"

rm -rf "$W"
ls -la "$OUT"
