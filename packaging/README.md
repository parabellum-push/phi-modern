# OpenCL on the Intel Xeon Phi x100 (Knights Corner) under Debian

Everything needed to use a Xeon Phi x100 card as an OpenCL 1.2 device from a current Debian host.

| Package (`debs/`) | What it is |
|---|---|
| `mpss-modules-dkms` | Intel's host driver `mic.ko`, ported to Linux 6.12 and 7.x |
| `mpss-host` | Intel's MPSS 3.8.6 host programs (mpssd, micctrl, micinfo, micsmc, COI) with systemd units |
| `phi-card-debian` | The card's system: Linux 7.3.9 for Knights Corner, a small Debian, Intel's COI daemon |
| `phi-opencl` | Installer for Intel's OpenCL runtime 14.2, and tests |

Intel's OpenCL runtime itself is **not** included, because its licence does not allow others to pass it on.
You need to get this one file yourself:

| | |
|---|---|
| File | `opencl_runtime_14.2_x64_4.5.0.8.tgz` (Intel OpenCL Runtime 14.2 for Linux x64, August 2014), 90,422,360 bytes |
| SHA-256 | `2f89eed6e8e1ebfd7d22ea4a10cfc63cbe8ffb41445d78e98de02f99806d2aac` |
| Where it goes | `/var/lib/phi-opencl/` (the installer makes this folder and waits for the file) |
| Intel's former address | `registrationcenter.intel.com/irc_nas/4181/opencl_runtime_14.2_x64_4.5.0.8.tgz`; no longer served there, web archives have copies |

`phi-opencl-setup` checks the file, shows Intel's licence and installs the runtime unmodified.

## Tested
Card 31S1P (57 cores, 8 GB), host Debian 14 "forky", kernel 7.3.9. The driver also builds for Debian 13 (6.12).
**Not tested:** other x100 cards (3120, 5110, 7120, SE10), more than one card (only the first one is set up), OpenCL on a Debian 13 host,
hosts with an AMD processor (Intel's runtime loads there, but its CPU device does not work; the card itself could not be tried).
x200 cards (Knights Landing) do not work with this.

## Before you start
- BIOS: switch on "Above 4G decoding" (also called "MMIO above 4 GB" or "64-bit BAR").
- Cooling: cards without a fan need strong airflow through the fins, or they shut down within minutes.
- Secure Boot: off, or enrol the driver's key once: `mokutil --import /var/lib/dkms/mok.pub`, then reboot.
- The host needs its Debian package sources during installation.

## Install
    tar -xf phi-opencl-1.0.tar
    cd phi-opencl-1.0
    sudo ./install.sh

The script asks before it changes anything. By hand:

    sudo apt install linux-headers-amd64 ./debs/*.deb
    sudo phi-card setup          # card's disk, mpss configuration, first start (about a minute)
    sudo cp opencl_runtime_14.2_x64_4.5.0.8.tgz /var/lib/phi-opencl/
    sudo phi-opencl-setup        # Intel's runtime, asks for the licence
    phi-opencl-test              # expected: three times "0 wrong", then PASS

After that the card starts with the host and ordinary OpenCL programs find it. `clinfo -l` shows platform "Intel(R) OpenCL" with
"Intel(R) Many Integrated Core Acceleration Card". Intel's platform also offers the host's CPU; ask for `CL_DEVICE_TYPE_ACCELERATOR` to get the card.

`phi-opencl-test --bench` on the 31S1P: 1800-1860 GFLOP/s (single precision multiply-add), 85-97 GB/s (triad), PCIe 4.1-7.6 GB/s to the card, 3.3 GB/s back.

## Use
    sudo phi-card status            # state of card, COI, OpenCL
    sudo phi-card ssh               # root shell on the card
    sudo phi-card off               # Intel's own card system at the next start of mpss (OpenCL works there too); "on" goes back
    sudo systemctl restart mpss     # restart the card
    micsmc -t -f                    # temperature, power

## Known limits
- Intel's release notes: OpenCL 1.2, no images, no sub-devices, `clEnqueueFillBuffer` crashes in out-of-order queues.
- Large buffers need 2 MB pages on the card. `/etc/init.d/coi` allows 3000 of them; if you lower that, such programs hang without an error.
- Do not put Intel's `intel-loader/libOpenCL.so.1` into `LD_LIBRARY_PATH`: it hides all other OpenCL platforms.
- The addresses 172.31.1.1 (card) and 172.31.1.254 (host) are built into the card's system.
- The card's own Debian has no compiler. In its C library the Bessel functions j0, j1, y0, y1 are inexact near their zeros. OpenCL programs do not use that library.

## Security
- Each installation makes its own ssh key (`/var/lib/phi-card/ssh`), and the card makes its own host keys at its first start.
- The card's console (`/dev/ttyMIC0`) logs in as root without a password. If the card's disk cannot be mounted, a rescue system starts with an open
  telnet root shell on 172.31.1.1. Both are reachable only from the host: do not route or bridge that network.
- Every user of the host can start programs on the card (they run there as `micuser`).

## Problems
- `phi-card setup` finds no card: BIOS setting above; `lspci -d 8086: | grep -i co-processor`.
- Driver missing after a kernel update: `apt install linux-headers-amd64`, then `dkms autoinstall`.
- DMA errors in `dmesg`, or the card never comes online: start the host with `iommu=pt`.
- Logs: `journalctl -u mpss`, `sudo phi-card ssh cat /var/log/coi.log`. More about MPSS: `/usr/share/doc/mpss-host/README.Debian`.

## Remove
    sudo phi-opencl-setup --remove
    sudo apt purge phi-opencl phi-card-debian mpss-host mpss-modules-dkms

This also deletes the card's disk. `/etc/mpss/*.conf` (made by Intel's micctrl) and your copy of Intel's file stay.

## Licences and source
See `COPYRIGHT.md`. The source of the open parts is in `phi-opencl-1.0-source.tar`. Whoever passes on the packages must offer that file too.
This is not an Intel product, and Intel does not support it. No warranty.
