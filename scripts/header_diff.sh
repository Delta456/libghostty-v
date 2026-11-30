#!/usr/bin/env bash
# Show how the libghostty-vt C headers changed between two releases.
#
# Usage: scripts/header_diff.sh OLD_VERSION [NEW_VERSION]
#   NEW_VERSION defaults to the release in ghostty.pin, e.g.
#   scripts/header_diff.sh 1.0.1        # 1.0.1 -> pinned
#   scripts/header_diff.sh 1.0.1 1.0.2
# Downloads (once, into build/dl) and verifies the source tarballs.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source <(grep -E '^[A-Z_0-9]+=' "$root/ghostty.pin")
# shellcheck disable=SC1091
source "$root/scripts/release.sh"
old="${1:?usage: header_diff.sh OLD_VERSION [NEW_VERSION]}"
new="${2:-$GHOSTTY_VERSION}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
for v in "$old" "$new"; do
	tarball="$(release_tarball "$v")"
	tar -xzf "$tarball" -C "$tmp" "libghostty-vt-$v/include"
done
cd "$tmp"
diff -ru "libghostty-vt-$old/include/ghostty" "libghostty-vt-$new/include/ghostty" || true
