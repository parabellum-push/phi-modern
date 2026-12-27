#!/bin/sh
# scan-debs.sh [DIR]: scan every *_knc.deb under DIR (default /w/repo/pool) for
# instructions Knights Corner lacks. Run in the phi-tc container.
# Output: one line per ELF file with hits: "package file mnemonic:count ...";
# summary at the end. endbr64 is #UD on KNC (tested on the card 2026-12-23); pause and nopl are fine.
OD=/w/tc/bin/x86_64-linux-gnuknc-objdump
DIR=${1:-/w/repo/pool}
T=$(mktemp -d)
bad=0; total=0
for deb in $(find "$DIR" -name '*_knc.deb' | sort); do
	pkg=$(basename "$deb" | cut -d_ -f1)
	rm -rf "$T/x"; mkdir "$T/x"
	dpkg-deb -x "$deb" "$T/x" 2>/dev/null || { echo "$pkg: cannot unpack"; continue; }
	find "$T/x" -type f | while read -r f; do
		head -c4 "$f" 2>/dev/null | grep -q 'ELF' || continue
		case "$f" in */usr/lib/debug/*) continue ;; esac
		r=$($OD -d --no-show-raw-insn "$f" 2>/dev/null | awk '
			/%[xyz]mm|\tcmov|\tfcmov|\tfu?comip?|\tmfence|\tlfence|\tsfence|\tmovnti|\tclflush|\tprefetch(t|nta|w)|\tpopcnt|\tlzcnt|\txsave|\txrstor|\trdrand|\trdseed|\tcrc32|\tmovbe|\tclwb|\tvmov|\tmovdq|\tmovap|\tmovup|\tpxor|\tldmxcsr|\tstmxcsr|\tendbr64|\trdssp/ {
				split($0,a,"\t"); m=a[2]; sub(/ .*/,"",m); c[m]++ }
			END { for (k in c) printf "%s:%d ", k, c[k] }')
		[ -n "$r" ] || continue
		# static glibc: exactly the xsave/xrstor of the TLS-descriptor + lazy-binding
		# trampolines (cpuid-selected, never on KNC) and nothing else
		if [ "$(printf '%s\n' $r | sort | tr '\n' ' ')" = "xrstor:2 xsave:1 xsavec:1 " ] &&
		   ! $OD -p "$f" 2>/dev/null | grep -q NEEDED; then
			echo "ALLOWED $pkg ${f#$T/x} (static glibc xsave)"; continue
		fi
		if grep -qxF "$pkg ${f#$T/x}" /w/tools/scan-allow.txt 2>/dev/null; then
			echo "ALLOWED $pkg ${f#$T/x}"
		else
			echo "BAD $pkg ${f#$T/x} $r"
		fi
	done
done > "$T/out"
cat "$T/out"
echo "== $(grep -c '^ALLOWED' "$T/out") allowed (tools/scan-allow.txt)"
echo "== $(grep -c '^BAD' "$T/out") ELF files with forbidden instructions in $(grep '^BAD' "$T/out" | awk '{print $2}' | sort -u | wc -l) packages"
rm -rf "$T"
