#!/bin/sh
# usage: dpkg-buildflags-knc.sh Debian.pm : knc = builtin PIE, no branch protection
set -e
sed -i -e '/my %builtin_pie_arch = map/,/);/s/^\( *\)i386$/\1i386\n\1knc/' \
	-e 's/^\( *\)if (none { $cpu eq $_ } qw(amd64 arm64)) {$/\1if ($arch eq '"'knc'"' or none { $cpu eq $_ } qw(amd64 arm64)) {/' "$1"
grep -q '^ *knc$' "$1"
grep -q "arch eq 'knc' or none" "$1"
