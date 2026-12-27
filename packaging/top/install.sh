#!/bin/sh
# install.sh: OpenCL on a Xeon Phi x100 card (Knights Corner), Debian 13/14 host. Asks before it changes anything.
set -eu
cd "$(dirname "$0")"
die() { echo "install.sh: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "run this as root"
[ "$(dpkg --print-architecture)" = amd64 ] || die "the host must be Debian amd64"
echo "checking the files"; sha256sum -c --quiet SHA256SUMS || die "damaged download"
CARD=$(for d in /sys/bus/pci/devices/*; do [ "$(cat "$d/vendor")" = 0x8086 ] && case $(cat "$d/device") in 0x225*) echo "${d##*/}" ;; esac; done) || true
[ -n "$CARD" ] || echo "WARNING: no Xeon Phi x100 card seen on the PCI bus (vendor 8086, device 225x)"
if [ -f /sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c ] &&
   [ "$(od -An -tu1 -j4 -N1 /sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c | tr -d ' ')" = 1 ]; then
	echo "WARNING: Secure Boot is on. The driver needs its key enrolled: see README.md"
fi
cat <<X

This will
  1. install 4 packages from debs/ and what they need from Debian (kernel headers, dkms, ...)
  2. set up the card: /etc/mpss, /var/lib/phi-card (disk image, 8 GB sparse), the mpss service
  3. install Intel's OpenCL runtime 14.2 from a file you provide (see README.md), after you accept Intel's licence
The Intel MPSS files in these packages are under Intel's licence: licenses/intel-mpss-3.8.6.txt (Attachment B applies to you).
X
printf 'Read and accepted, go on? [yes/no] '; read -r a; [ "$a" = yes ] || exit 1
apt-get update
apt-get install -y "linux-headers-$(uname -r)" || echo "WARNING: no headers for the running kernel $(uname -r); boot the newest Debian kernel"
apt-get install -y ./debs/*.deb
phi-card setup
until phi-opencl-setup; do
	[ $? = 3 ] || exit 1
	printf '\nPut the file there now and press Enter (or stop with Ctrl-C and run phi-opencl-setup later): '; read -r a || exit 1
done
phi-opencl-test
