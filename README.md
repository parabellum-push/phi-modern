# This repo is AI-generated
i did test them, but feel free to dismiss it

# Intel Xeon Phi x100 (KNC) under Debian 14

Everything needed to use a Xeon Phi x100 card as an OpenCL 1.2 device under Debian 14 host

| Package (`debs/`) | What it is |
|---|---|
| `mpss-modules-dkms` | Intel's host driver `mic.ko`, for linux 6 or 7 |
| `mpss-host` | Intel's MPSS 3.8.6 host programs (mpssd, micctrl, micinfo, micsmc, COI) with systemd units |
| `phi-card-debian` | The card's system: Linux 7.3.9 image for KNC |
| `phi-opencl` | **Installer** for Intel's OpenCL runtime 14.2|

Intel's OpenCL runtime is **not** included, due to licencing issues.


You need to get this file yourself: Intel OpenCL Runtime 14.2 for Linux x64, August 2014

| | |
|---|---|
| File | `opencl_runtime_14.2_x64_4.5.0.8.tgz` 90,422,360 bytes |
| SHA-256 | `2f89eed6e8e1ebfd7d22ea4a10cfc63cbe8ffb41445d78e98de02f99806d2aac` |
| Where it belongs | `/var/lib/phi-opencl/` |
| Intel's former address | `registrationcenter.intel.com/irc_nas/4181/opencl_runtime_14.2_x64_4.5.0.8.tgz`; web archives have copies |

## Download

| Folder | Contents |
|---|---|
| `kernel/` | patches for linux 7.3.9 and the configuration |
| `card-drivers/` | Intel's MPSS drivers for linux 7.3.9 plus a new virtio disk driver |
| `initramfs/` | init script, BusyBox configuration |
| `debian/rebootstrap/` | changes that build Debian for Knights Corner |
| `packaging/` | `phi-card`, `phi-opencl-setup`, `install.sh`, tests, build scripts |

## Tested on
31S1P + Debian 14 kernel 7.3.9 (host)

## Install
    tar -xf phi-opencl-1.0.tar
    cd phi-opencl-1.0
    sudo ./install.sh
    sudo apt install linux-headers-amd64 ./debs/*.deb
    sudo phi-card setup          
    sudo cp opencl_runtime_14.2_x64_4.5.0.8.tgz /var/lib/phi-opencl/
    sudo phi-opencl-setup        
    phi-opencl-test              

After that, `clinfo -l` shows platform "Intel(R) OpenCL" "Intel(R) Many Integrated Core Acceleration Card". 

## Use
    sudo phi-card status            # state of card, COI, OpenCL
    sudo phi-card ssh               # root shell on the card
    sudo phi-card off               # Intel's own card system at the next start of mpss (OpenCL works there too); "on" goes back
    sudo systemctl restart mpss     # restart the card
    micsmc -t -f                    # temperature, power

## Known Issues
- Intel's release notes: OpenCL 1.2, no images, no sub-devices, `clEnqueueFillBuffer` crashes in out-of-order queues.

## Security
- Each installation makes its own ssh key (`/var/lib/phi-card/ssh`), and the card makes its own host keys at its first start.
- The card's console (`/dev/ttyMIC0`) logs in as root without a password. If the card's disk cannot be mounted, a rescue system starts with an open
  telnet root shell on 172.31.1.1. Both are reachable only from the host.
- Every user of the host can start programs on the card (they run there as `micuser`).

## Remove
    sudo phi-opencl-setup --remove
    sudo apt purge phi-opencl phi-card-debian mpss-host mpss-modules-dkms

## Licences and source
See `COPYRIGHT.md`. The source of the open parts is in `phi-opencl-1.0-source.tar`. Whoever passes on the packages must offer that file too.
This is not an Intel product, and Intel does not support it. No warranty.
