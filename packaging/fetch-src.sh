#!/bin/bash
# fetch-src.sh (container debian:forky; /d = dist): exact Debian source packages of the card image -> dist/src/debian
cd /d/src/debian; S=20261224T000000Z
printf 'deb-src http://deb.debian.org/debian forky main\ndeb-src http://deb.debian.org/debian sid main\ndeb-src [check-valid-until=no] http://snapshot.debian.org/archive/debian/%s forky main\ndeb-src [check-valid-until=no] http://snapshot.debian.org/archive/debian/%s sid main\n' $S $S > /etc/apt/sources.list
rm -f /etc/apt/sources.list.d/*; apt-get -qq update 2>&1 | tail -5
get() { p=$1 v=$2; [ -f .ok.$p ] && return; for t in 1 2; do apt-get -qq source --download-only "$p=$v" >/dev/null 2>/tmp/$p.err && { touch .ok.$p; return; }; sleep 2; done; echo "MISSING $p $v: $(tail -1 /tmp/$p.err)"; }
export -f get; grep -vE '^coi-k1om ' /d/work/sources.txt | sed -E 's/\+knc[0-9]+$//; s/\+b[0-9]+$//' | xargs -P4 -L1 bash -c 'get "$0" "$1"'
chown -R 1000:1000 .; ls *.dsc | wc -l; du -sh .
