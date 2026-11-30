#!/usr/bin/env bash
# Compare the C API declared by the libghostty-vt headers against the
# `fn C.ghostty_*` declarations in these bindings.
#
# Usage: scripts/api_check.sh [INCLUDE_DIR]
#   INCLUDE_DIR defaults to the module's include/ (the headers it compiles
#   against).
#
# Prints functions that exist upstream but are not bound ("missing") and
# functions the bindings declare that no longer exist upstream ("stale").
# Exits non-zero if anything is stale or missing (excluding wasm-only APIs).
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
inc="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/include}"
hdr="$inc/ghostty/vt"
[[ -d "$hdr" ]] || { echo "no headers at $hdr" >&2; exit 2; }

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

# Upstream: every GHOSTTY_API function, minus wasm-only helpers. Comments are
# stripped first so example code in doc comments isn't mistaken for API.
find "$hdr" -name '*.h' ! -name wasm.h -print0 \
	| xargs -0 cat \
	| perl -0777 -pe 's{/\*.*?\*/}{}gs; s{//[^\n]*}{}g' \
	| tr '\n' ' ' | grep -oE 'GHOSTTY_API[^;(]*\(' \
	| grep -oE 'ghostty_[a-z0-9_]+ *\($' | tr -d ' (' | sort -u > "$tmp/upstream"

# Bindings: fn C.ghostty_xxx( declarations.
grep -rhoE '^fn C\.ghostty_[a-z0-9_]+\(' --include='*.v' \
	"$root"/src \
	| sed -E 's/^fn C\.//; s/\($//' | sort -u > "$tmp/bound"

missing="$(comm -23 "$tmp/upstream" "$tmp/bound")"
stale="$(comm -13 "$tmp/upstream" "$tmp/bound")"

echo "upstream functions: $(wc -l < "$tmp/upstream")   bound: $(wc -l < "$tmp/bound")"
status=0
if [[ -n "$missing" ]]; then
	echo; echo "== missing (upstream, not bound) =="; echo "$missing"; status=1
fi
if [[ -n "$stale" ]]; then
	echo; echo "== stale (bound, no longer upstream) =="; echo "$stale"; status=1
fi
[[ $status == 0 ]] && echo "API coverage complete."
exit $status
