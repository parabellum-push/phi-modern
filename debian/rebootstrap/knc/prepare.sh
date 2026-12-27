#!/bin/sh
# Run as root in a fresh debian:forky container before bootstrap.sh: teach this
# system's dpkg the knc architecture. dpkg-divert keeps the tables across dpkg upgrades.
set -e
D=/usr/share/dpkg
for t in ostable tupletable; do
	if ! dpkg-divert --list | grep -q "$D/$t"; then
		dpkg-divert --add --rename --divert $D/$t.distrib $D/$t
		cp $D/$t.distrib $D/$t
	fi
done
grep -q gnuknc $D/ostable || sed -i -e 's/^x32-gnu-linux\t.*/&\nknc-gnu-linux\t\tlinux-gnuknc\t\tlinux[^-]*-gnuknc/' $D/ostable
grep -q knc-gnu-linux-amd64 $D/tupletable || sed -i -e 's/^x32-gnu-linux-amd64\t.*/&\nknc-gnu-linux-amd64\t\tknc/' $D/tupletable
if command -v dpkg-architecture >/dev/null; then dpkg-architecture -aknc -qDEB_HOST_GNU_TYPE; fi
# dpkg-buildflags: our gcc is built with --enable-default-pie (else the pie-*.specs
# force -fPIE over -fPIC when LDFLAGS reach compile lines, e.g. libtommath), and
# ENDBR64 is #UD on Knights Corner (no -fcf-protection).
P=/usr/share/perl5/Dpkg/Vendor/Debian.pm
test -f $P || { apt-get -qq update; apt-get -qq install -y --no-install-recommends libdpkg-perl >/dev/null; rm -rf /var/lib/apt/lists/*; } # drop the lists: docker apt keeps them .lz4, bootstrap.sh cats them
if ! dpkg-divert --list | grep -q "$P"; then
	dpkg-divert --add --rename --divert $P.distrib $P
	cp $P.distrib $P
	sh "$(dirname "$0")/dpkg-buildflags-knc.sh" $P
fi
if command -v dpkg-buildflags >/dev/null; then
	echo "knc CFLAGS: $(DEB_BUILD_MAINT_OPTIONS=hardening=+all dpkg-buildflags -aknc --get CFLAGS 2>/dev/null || DEB_HOST_ARCH=knc DEB_BUILD_MAINT_OPTIONS=hardening=+all dpkg-buildflags --get CFLAGS)"
fi
# ld.so.cache cannot tell knc from amd64 libraries (same EM and flags), so knc test programs run by
# meson/cmake would load the amd64 libc and die with SIGFPE. Without a cache every ld.so searches its
# own multiarch directory, which is right for both.
if ! dpkg-divert --list | grep -q /usr/sbin/ldconfig; then
	dpkg-divert --add --rename --divert /usr/sbin/ldconfig.distrib /usr/sbin/ldconfig
	ln -s /bin/true /usr/sbin/ldconfig
fi
rm -f /etc/ld.so.cache /var/cache/ldconfig/aux-cache
