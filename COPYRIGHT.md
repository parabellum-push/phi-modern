# Licences

| Part | Licence |
|---|---|
| Card kernel (Linux 7.3.9 + Knights Corner patches), card drivers, host driver `mic.ko` | GPL-2 |
| BusyBox (initramfs) | GPL-2 |
| Debian packages on the card | each package's own, in `/usr/share/doc/*/copyright` on the card |
| `phi-card`, `phi-opencl-setup`, `phi-opencl-test`, `install.sh`, test programs, service files | GPL-2 |
| COI, MYO, libscif, mpssd, micmgmt | LGPL-2.1 / GPL-2 (see their `COPYING` in the source archive) |
| Other Intel MPSS 3.8.6 programs, flash images and card boot files in `mpss-host` | Intel's MPSS licence, `licenses/intel-mpss-3.8.6.txt` |
| Intel OpenCL runtime 14.2 | Intel's EULA. Not included; provided by the user |

## Intel MPSS
Intel's MPSS licence allows distribution in binary form, only under the end user licence in its Attachment B and only for use with Intel Xeon Phi
products. That licence applies to you as the recipient: use inside your organisation, no reverse engineering, no removal of notices.

## Source
`phi-opencl-1.0-source.tar` contains: the kernel source, patches and configuration; the card drivers; BusyBox; the exact Debian source packages of
the card's system with the changes for Knights Corner; Intel's source archives for the GPL and LGPL parts of MPSS; all build scripts.
Left out of Intel's archives (marked `+stripped`) and of `mpss-host`: sample code under Intel's sample licence, and files whose notices say "Intel Confidential"
or forbid distribution. They were documentation, samples and comment headers; `packaging/strip-samples.sh` in that archive shows exactly what.
The gcc patches behind the card's `libgcc` and `libstdc++` are only in that archive (`debian/rebootstrap/knc/`), not in this repository.
Intel's complete source release, including what its own card system (`phi-card off`) is made of: https://archive.org/details/intel-mpss-3.8.6
