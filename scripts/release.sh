# Helpers for scripts that work with libghostty-vt releases. Source it:
#   source "$root/scripts/release.sh"
# shellcheck shell=bash

# The minisign key that signs libghostty-vt (and Ghostty) releases, from
# https://lib.ghostty.org/vt/installing.html.
GHOSTTY_MINISIGN_KEY=RWQlAjJC23149WL2sEpT/l0QKy7hMIFhYdQOFy0Z7z7PbneUgvlsnYcV

release_url() { echo "https://release.files.ghostty.org/libghostty-vt/$1"; }

# release_sums VERSION: download the release's SHA256SUMS into build/dl and
# print its path. The signature is checked when minisign is installed;
# otherwise a warning says how to check it by hand.
release_sums() {
	local version="$1" dir="$root/build/dl"
	local sums="$dir/SHA256SUMS-$version"
	mkdir -p "$dir"
	if [[ ! -f "$sums" ]]; then
		curl -fsSL -o "$sums.part" "$(release_url "$version")/SHA256SUMS" \
			|| { echo "!! no libghostty-vt release $version" >&2; return 1; }
		curl -fsSL -o "$sums.minisig" "$(release_url "$version")/SHA256SUMS.minisig"
		mv "$sums.part" "$sums"
	fi
	if command -v minisign >/dev/null; then
		minisign -Vq -P "$GHOSTTY_MINISIGN_KEY" -m "$sums" -x "$sums.minisig" >&2 \
			|| { rm -f "$sums" "$sums.minisig"; echo "!! SHA256SUMS of $version: bad signature" >&2; return 1; }
		echo ">> SHA256SUMS of $version: signature OK" >&2
	else
		echo "!! minisign not installed: the SHA256SUMS signature of $version was not checked." >&2
		echo "!!   check it with: minisign -V -P $GHOSTTY_MINISIGN_KEY -m $sums -x $sums.minisig" >&2
	fi
	echo "$sums"
}

# release_sum SUMS FILE: the SHA-256 of FILE listed in SUMS.
release_sum() {
	awk -v f="$2" '$2 == f { print $1 }' "$1"
}

# sha256_of FILE
sha256_of() {
	if command -v sha256sum >/dev/null; then
		sha256sum "$1" | cut -d' ' -f1
	else
		shasum -a 256 "$1" | cut -d' ' -f1
	fi
}

# release_tarball VERSION: download and verify the source tarball of VERSION
# into build/dl, and print its path.
release_tarball() {
	local version="$1" name="libghostty-vt-$1.tar.gz" sums want file
	sums="$(release_sums "$version")" || return 1
	want="$(release_sum "$sums" "$name")"
	file="$root/build/dl/$name"
	[[ -f "$file" ]] || curl -fsSL -o "$file" "$(release_url "$version")/$name"
	if [[ "$(sha256_of "$file")" != "$want" ]]; then
		rm -f "$file"
		echo "!! $name does not match its SHA256SUMS" >&2
		return 1
	fi
	echo "$file"
}
