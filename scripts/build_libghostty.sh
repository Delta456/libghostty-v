#!/usr/bin/env bash
# Build libghostty-vt from the release pinned in ghostty.pin.
#
# Usage: scripts/build_libghostty.sh [PREFIX]
#
#   PREFIX            install prefix (default: $GHOSTTY_PREFIX or ./build/ghostty-vt)
#   ZIG               zig executable; if unset, a zig on PATH with the pinned
#                     major.minor is used, else the pinned Zig is downloaded
#                     into ./build/zig-<target>-<version>
#   GHOSTTY_CPU       target CPU (default: baseline, so programs that link the
#                     library run on any CPU of the architecture; `native` is
#                     faster but only for this machine and newer ones)
#   GHOSTTY_OPTIMIZE  Zig optimize mode (default: ReleaseFast)
#   GHOSTTY_SRC       build this Ghostty checkout instead of the pinned release
#                     (for trying unreleased commits; needs network access for
#                     its Zig packages)
#   GHOSTTY_KEEP_BUILD_FILES=1  keep the unpacked sources and Zig's caches
#                     (several hundred MB) after a successful build
#
# The release's source and dependency tarballs are downloaded once into
# ./build/dl, checked against the SHA-256 sums in ghostty.pin, and built
# offline (`zig build --system`), as Ghostty's PACKAGING-LIBGHOSTTY.md
# describes. Only curl, tar and a SHA-256 tool are needed.
#
# With the default PREFIX the V module finds the library by itself. For any
# other PREFIX, point pkg-config at it:
#   export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig"
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source <(grep -E '^[A-Z_0-9]+=' "$root/ghostty.pin")

build="$root/build"
prefix="${1:-${GHOSTTY_PREFIX:-$build/ghostty-vt}}"
cpu="${GHOSTTY_CPU:-baseline}"
optimize="${GHOSTTY_OPTIMIZE:-ReleaseFast}"
release_url="https://release.files.ghostty.org/libghostty-vt/$GHOSTTY_VERSION"
mkdir -p "$build"

# Skip the build when PREFIX already holds this exact build.
stamp_file="$prefix/libghostty-v.stamp"
want_stamp="${GHOSTTY_SRC:+src=$GHOSTTY_SRC }$GHOSTTY_VERSION $GHOSTTY_SHA256 $GHOSTTY_DEPS_SHA256 cpu=$cpu optimize=$optimize"
if [[ -z "${GHOSTTY_SRC:-}" && "$(cat "$stamp_file" 2>/dev/null || true)" == "$want_stamp" ]]; then
	echo ">> libghostty-vt $GHOSTTY_VERSION (cpu: $cpu) is already built in $prefix"
	exit 0
fi

sha256() {
	if command -v sha256sum >/dev/null; then
		sha256sum "$1" | cut -d' ' -f1
	else
		shasum -a 256 "$1" | cut -d' ' -f1
	fi
}

# --- Zig -------------------------------------------------------------------
# fetch_zig TARGET: download the Zig tarball into build/dl and check it
# against the SHA-256 in ziglang.org's release index, and against Zig's
# minisign signature when minisign is installed.
zig_key="RWSGOq2NVecA2UPNdBUZykf1CCb147pkmdtYxgb3Ti+JO/wCYvhbAb/U"
fetch_zig() {
	local name="zig-$1-$ZIG_VERSION.tar.xz"
	local url="https://ziglang.org/download/$ZIG_VERSION/$name" file="$build/dl/$name"
	mkdir -p "$build/dl"
	echo ">> downloading Zig $ZIG_VERSION ($1)"
	# Fetch the whole index first: piping it into awk, which stops at the
	# first match, would make curl fail writing the rest.
	local index want
	index="$(curl -fsSL https://ziglang.org/download/index.json)"
	want="$(awk -v u="\"$url\"" 'index($0, u) { f = 1; next } f && /"shasum"/ { gsub(/[",]/, ""); print $2; exit }' <<<"$index")"
	if [[ -z "$want" ]]; then
		echo "!! Zig's release index has no $name; set ZIG=/path/to/zig-$ZIG_VERSION" >&2
		exit 1
	fi
	curl -fsSL -o "$file.part" "$url"
	if [[ "$(sha256 "$file.part")" != "$want" ]]; then
		rm -f "$file.part"
		echo "!! $name doesn't match the SHA-256 in Zig's release index; it has been deleted" >&2
		exit 1
	fi
	if command -v minisign >/dev/null; then
		curl -fsSL -o "$file.minisig" "$url.minisig"
		minisign -Vm "$file.part" -x "$file.minisig" -P "$zig_key" -q \
			|| { rm -f "$file.part" "$file.minisig"; echo "!! bad signature on $name" >&2; exit 1; }
	fi
	mv "$file.part" "$file"
}

zig_series="${ZIG_VERSION%.*}" # 0.17.1 -> 0.17
if [[ -z "${ZIG:-}" ]]; then
	if command -v zig >/dev/null && [[ "$(zig version)" == "$zig_series".* ]]; then
		ZIG=zig
	else
		case "$(uname -s)-$(uname -m)" in
			Linux-x86_64) zt=x86_64-linux ;;
			Linux-aarch64) zt=aarch64-linux ;;
			Darwin-x86_64) zt=x86_64-macos ;;
			Darwin-arm64) zt=aarch64-macos ;;
			FreeBSD-amd64) zt=x86_64-freebsd ;;
			*) echo "unsupported host; set ZIG=/path/to/zig-$ZIG_VERSION" >&2; exit 1 ;;
		esac
		zdir="$build/zig-$zt-$ZIG_VERSION"
		if [[ ! -x "$zdir/zig" ]]; then
			fetch_zig "$zt"
			tar -xJf "$build/dl/zig-$zt-$ZIG_VERSION.tar.xz" -C "$build"
		fi
		ZIG="$zdir/zig"
	fi
fi
echo ">> zig: $ZIG ($("$ZIG" version))"

# --- Source -----------------------------------------------------------------
# fetch NAME SHA256: download NAME from the release into build/dl (once) and
# check it against the pinned sum.
fetch() {
	local name="$1" want="$2" file="$build/dl/$1"
	mkdir -p "$build/dl"
	if [[ ! -f "$file" ]]; then
		echo ">> downloading $name"
		curl -fsSL -o "$file.part" "$release_url/$name"
		mv "$file.part" "$file"
	fi
	local got
	got="$(sha256 "$file")"
	if [[ "$got" != "$want" ]]; then
		rm -f "$file"
		echo "!! $name: SHA-256 is $got, ghostty.pin expects $want" >&2
		echo "!! the download was corrupted or tampered with; it has been deleted, run again to retry" >&2
		exit 1
	fi
}

build_args=(-Doptimize="$optimize" -Dcpu="$cpu" --prefix "$prefix")
if [[ -n "${GHOSTTY_SRC:-}" ]]; then
	# A Git checkout builds the Ghostty app unless told to build the library.
	src="$GHOSTTY_SRC"
	build_args+=(-Demit-lib-vt)
	echo ">> building the checkout $src (not the pinned release)"
else
	src="$build/libghostty-vt-$GHOSTTY_VERSION"
	deps="$build/libghostty-vt-$GHOSTTY_VERSION-deps"
	fetch "libghostty-vt-$GHOSTTY_VERSION.tar.gz" "$GHOSTTY_SHA256"
	fetch "libghostty-vt-$GHOSTTY_VERSION-deps.tar.gz" "$GHOSTTY_DEPS_SHA256"
	# Unpack afresh whenever the pinned sums change.
	stamp="$GHOSTTY_SHA256 $GHOSTTY_DEPS_SHA256"
	if [[ "$(cat "$src/.libghostty-v-unpacked" 2>/dev/null || true)" != "$stamp" ]]; then
		rm -rf "$src" "$deps"
		tar -xzf "$build/dl/libghostty-vt-$GHOSTTY_VERSION.tar.gz" -C "$build"
		tar -xzf "$build/dl/libghostty-vt-$GHOSTTY_VERSION-deps.tar.gz" -C "$build"
		echo "$stamp" > "$src/.libghostty-v-unpacked"
	fi
	build_args+=(--system "$deps")
fi

# --- Build ------------------------------------------------------------------
echo ">> building libghostty-vt $GHOSTTY_VERSION (cpu: $cpu) -> $prefix"
# Remove the previous build's headers, so a header a new release dropped
# doesn't linger (only ours: PREFIX may be shared, like /usr/local).
rm -rf "$prefix/include/ghostty"
(cd "$src" && ZIG_GLOBAL_CACHE_DIR="$build/zig-cache" ZIG_LOCAL_CACHE_DIR="$build/zig-cache/local" \
	"$ZIG" build "${build_args[@]}")
echo "$want_stamp" > "$stamp_file"
# The unpacked release and the caches are only needed to build again; the
# tarballs stay in build/dl, so a later build re-creates them quickly.
if [[ -z "${GHOSTTY_SRC:-}" && -z "${GHOSTTY_KEEP_BUILD_FILES:-}" ]]; then
	rm -rf "$src" "$deps" "$build/zig-cache"
fi
echo ">> done: $(grep '^Version' "$prefix/lib/pkgconfig/libghostty-vt.pc")"
echo
if [[ "$prefix" == "$build/ghostty-vt" ]]; then
	echo "The libghostty V module finds this build automatically; nothing else to set up."
else
	echo "To use this build, point pkg-config at it:"
	echo "  export PKG_CONFIG_PATH=\"$prefix/lib/pkgconfig\""
fi
