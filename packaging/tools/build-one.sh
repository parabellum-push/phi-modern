#!/bin/sh
# build-one.sh PKG [PROFILES] [BASE] [STAMP]: cross-build one Debian source package in its own container and repo copy (repo-app-PKG, from BASE,
# default repo-binutils: never repo/, see PITFALL in the notes). Log: repo-app-PKG/bootstrap.log, ends with EXIT=. Then tools/merge-repo.sh.
set -e; cd ~/phi-debian; p=$1; b=${3:-repo-binutils}; d=repo-app-$p; s=${4:-$p}; docker rm -f phi-job-$p >/dev/null 2>&1 || true
docker run --rm -v $PWD:/w phi-rb-ready sh -ec "cd /w; rm -rf $d; mkdir -p $d/archive; cp -a $b/conf $b/db $b/dists $b/stamps $d/; cp -al $b/pool $d/pool; chmod 777 $d; rm -f $d/stamps/$p; [ $p != binutils ] || rm -f $d/stamps/binutils_2"
docker run -d --name phi-job-$p -e KNC_PART=one -e KNC_PKG=$p -e KNC_PROFILES="$2" -e KNC_STAMP=$s -v $PWD/rebootstrap:/rb:ro -v $PWD/$d:/repo phi-rb-ready sh -c 'sh /rb/bootstrap.sh HOST_ARCH=knc SUITE=forky GCC_VER=17 REPODIR=/repo "DEB_BUILD_OPTIONS=\"nocheck noddebs parallel=8\"" > /repo/bootstrap.log 2>&1; echo EXIT=$? >> /repo/bootstrap.log' >/dev/null
