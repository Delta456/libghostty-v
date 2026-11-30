#!/usr/bin/env bash
# The session `record` records by default (the README's demo). Every line is
# printed by this script or by the real commands it runs; libghostty does the
# rest. `record` runs it from the repository root.

# rep S N: S repeated N times.
rep() {
	local out='' k
	for ((k = 0; k < $2; k++)); do out+=$1; done
	printf '%s' "$out"
}

prompt() {
	printf '\e[1;38;2;125;196;228m~/libghostty-v\e[0m \e[38;2;198;160;246m❯\e[0m '
	sleep 0.5
	printf '%s\n' "$1"
	sleep 0.3
}

printf '\e]2;libghostty-v\a'

prompt 'ls examples'
ls --color=always -C examples 2>/dev/null || ls examples
sleep 1

prompt 'styles'
printf '\e[1mbold\e[0m  \e[3mitalic\e[0m  \e[4munderline\e[0m  \e[4:3;58;2;243;139;168mcurly\e[0m  \e[4:2mdouble\e[0m  \e[4:4;58;5;14mdotted\e[0m  '
printf '\e[9mstrike\e[0m  \e[2mfaint\e[0m  \e[7m inverse \e[0m  \e[53moverline\e[0m\n'
sleep 1

prompt 'colors'
for i in 0 1 2 3 4 5 6 7; do printf '\e[48;5;%dm    ' "$i"; done; printf '\e[0m\n'
for i in 8 9 10 11 12 13 14 15; do printf '\e[48;5;%dm    ' "$i"; done; printf '\e[0m\n'
for i in $(seq 0 63); do
	r=$((255 - i * 4)); g=$((i * 4)); b=$((128 + i * 2))
	printf '\e[48;2;%d;%d;%dm ' "$r" "$g" "$b"
done
printf '\e[0m\n'
sleep 1

prompt 'unicode'
printf 'wide 漢字かな · emoji 🚀✨👻 · accents é ñ ü · symbols ✓ ✗ → ★ λ\n'
sleep 1

prompt 'build'
for i in $(seq 0 10); do
	done_n=$((i * 3)); todo_n=$((30 - i * 3))
	printf '\r\e[38;2;166;227;161m%s\e[38;2;88;91;112m%s\e[0m %3d%%' \
		"$(rep █ "$done_n")" "$(rep ░ "$todo_n")" $((i * 10))
	sleep 0.15
done
printf '\n\e[1;38;2;166;227;161m✓\e[0m done\n'
sleep 0.4
printf '\e[1;38;2;125;196;228m~/libghostty-v\e[0m \e[38;2;198;160;246m❯\e[0m '
sleep 2
