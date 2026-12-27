#!/bin/sh
# Start (or restart from stamps) the knc rebootstrap in container phi-rb. Log: ~/phi-debian/repo/bootstrap.log
docker rm -f phi-rb >/dev/null 2>&1
# source packages to build again (one per line in repo/rebuild.txt): drop debs + stamps first
if [ -s "$HOME/phi-debian/repo/rebuild.txt" ]; then
	docker run --rm -v $HOME/phi-debian/repo:/repo phi-rb-dbg4 sh -c 'apt-get -qq update; apt-get -qq install -y reprepro >/dev/null 2>&1
	while read -r p; do reprepro -b /repo removesrc rebootstrap "$p" >/dev/null 2>&1; rm -f "/repo/stamps/$p" "/repo/stamps/${p}"_[0-9]; echo "will rebuild $p"; done < /repo/rebuild.txt && rm /repo/rebuild.txt'
fi
docker run -d --name phi-rb -v $HOME/phi-debian/rebootstrap:/rb:ro -v $HOME/phi-debian/repo:/repo debian:forky sh -c '/rb/knc/prepare.sh && sh /rb/bootstrap.sh HOST_ARCH=knc SUITE=forky GCC_VER=17 REPODIR=/repo "DEB_BUILD_OPTIONS=\"nocheck noddebs parallel=16\"" > /repo/bootstrap.log 2>&1; echo EXIT=$? >> /repo/bootstrap.log'
