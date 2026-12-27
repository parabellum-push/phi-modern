FROM debian:forky
RUN sed -i 's/^Types: deb$/Types: deb deb-src/' /etc/apt/sources.list.d/debian.sources && \
    apt-get update && \
    apt-get install -y --no-install-recommends build-essential devscripts dpkg-dev quilt \
      bison flex texinfo gawk python3 libgmp-dev libmpfr-dev libmpc-dev libisl-dev zlib1g-dev \
      libzstd-dev file xz-utils bzip2 wget ca-certificates git rsync bc cpio kmod libelf-dev libssl-dev \
      dwarves debootstrap qemu-user && \
    rm -rf /var/lib/apt/lists/*
