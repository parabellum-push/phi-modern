#!/bin/sh
# run-part.sh net|gcc [jobs]: build one independent part next to the main bootstrap, in container
# phi-rb-<part> with its own repo copy repo-<part> (merge the new debs with merge-part.sh).
set -e
P=$1; J=${2:-16}; cd "$HOME/phi-debian"
docker rm -f phi-rb-$P >/dev/null 2>&1 || true
if [ ! -d repo-$P/stamps ]; then
	mkdir -p repo-$P
	# reprepro in the main build must be idle while its database is copied
	while :; do
		while docker top phi-rb-none -eo pid,args 2>/dev/null | grep -q '[r]eprepro'; do sleep 1; done
		a=$(stat -c %Y repo/db/packages.db); rm -rf repo-$P/*
		cp -a repo/conf repo/db repo/dists repo/pool repo/stamps repo-$P/
		b=$(stat -c %Y repo/db/packages.db)
		[ "$a" = "$b" ] && ! docker top phi-rb-none -eo pid,args 2>/dev/null | grep -q '[r]eprepro' && break
	done
	mkdir -p repo-$P/archive; (cd repo-$P; find pool -name '*.deb' | sort > base-debs.txt)
fi
docker run -d --name phi-rb-$P -e KNC_PART=$P -v $HOME/phi-debian/rebootstrap:/rb:ro -v $HOME/phi-debian/repo-$P:/repo debian:forky sh -c '/rb/knc/prepare.sh && sh /rb/bootstrap.sh HOST_ARCH=knc SUITE=forky GCC_VER=17 REPODIR=/repo "DEB_BUILD_OPTIONS=\"nocheck noddebs parallel='$J'\"" > /repo/bootstrap.log 2>&1; echo EXIT=$? >> /repo/bootstrap.log'
