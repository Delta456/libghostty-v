#!/usr/bin/env bash
# Move the bindings to a new libghostty-vt release.
#
# Usage: scripts/update_libghostty.sh NEW_VERSION [ZIG_VERSION]
#   e.g. scripts/update_libghostty.sh 1.0.3
#
# 1. downloads the release's SHA256SUMS (checking its minisign signature
#    when minisign is installed) and writes the version, the tarball sums
#    and the Zig version into ghostty.pin. ZIG_VERSION defaults to the
#    release's minimum_zig_version (build.zig.zon).
# 2. builds libghostty-vt from the new release (build/ghostty-vt)
# 3. writes the C header diff old..new to build/header-diff.patch and copies
#    the new headers into include/, which the module compiles against
# 4. runs the API coverage check (new/removed functions) and the ABI check
# 5. runs the test suite
#
# It never edits binding code: read the report, update the *.c.v files,
# then re-run `make api-check test`. Commit ghostty.pin and include/ with
# the binding changes.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
# shellcheck disable=SC1091
source scripts/release.sh
new="${1:?usage: update_libghostty.sh NEW_VERSION [ZIG_VERSION]}"
old="$(grep -E '^GHOSTTY_VERSION=' ghostty.pin | cut -d= -f2)"

sums="$(release_sums "$new")" || exit 1
src_sum="$(release_sum "$sums" "libghostty-vt-$new.tar.gz")"
deps_sum="$(release_sum "$sums" "libghostty-vt-$new-deps.tar.gz")"
if [[ -z "$src_sum" || -z "$deps_sum" ]]; then
	echo "!! SHA256SUMS of $new lists no source or dependency tarball" >&2
	exit 1
fi
zig="${2:-}"
if [[ -z "$zig" ]]; then
	tarball="$(release_tarball "$new")" || exit 1
	zig="$(tar -xzf "$tarball" "libghostty-vt-$new/build.zig.zon" -O \
		| sed -nE 's/.*minimum_zig_version *= *"([^"]+)".*/\1/p')"
	[[ -n "$zig" ]] || { echo "!! no minimum_zig_version in build.zig.zon; pass ZIG_VERSION" >&2; exit 1; }
fi
sed -i.bak -E \
	-e "s/^GHOSTTY_VERSION=.*/GHOSTTY_VERSION=$new/" \
	-e "s/^GHOSTTY_SHA256=.*/GHOSTTY_SHA256=$src_sum/" \
	-e "s/^GHOSTTY_DEPS_SHA256=.*/GHOSTTY_DEPS_SHA256=$deps_sum/" \
	-e "s/^ZIG_VERSION=.*/ZIG_VERSION=$zig/" ghostty.pin
rm -f ghostty.pin.bak
echo ">> pin: $old -> $new (Zig $zig)"

prefix="$root/build/ghostty-vt"
scripts/build_libghostty.sh "$prefix" || { echo "!! build failed (see above)"; exit 1; }
export PKG_CONFIG_PATH="$prefix/lib/pkgconfig"

diff -ru include/ghostty "$prefix/include/ghostty" > build/header-diff.patch
echo ">> header diff: build/header-diff.patch ($(grep -c '^[-+][^-+]' build/header-diff.patch) changed lines)"
rm -rf include/ghostty
cp -r "$prefix/include/ghostty" include/
tar -xzf "build/dl/libghostty-vt-$new.tar.gz" "libghostty-vt-$new/LICENSE" -O > include/LICENSE
echo ">> headers copied into include/"

echo; echo ">> API coverage"
scripts/api_check.sh include; api=$?
echo; echo ">> ABI (enum values, struct layouts)"
scripts/abi_check.py || api=1

echo; echo ">> tests"
make test; tests=$?

echo
if [[ $api == 0 && $tests == 0 ]]; then
	echo "OK: bindings build and pass against libghostty-vt $new"
else
	echo "Needs work: api_check=$api tests=$tests — see above and build/header-diff.patch"
	exit 1
fi
