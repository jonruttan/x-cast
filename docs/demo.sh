#!/bin/sh
# docs/demo.sh -- the session docs/demo.svg shows.
#
# It writes what a terminal would show of someone typing three x-cast
# commands, and runs each for its real output.  Piped to `pipe` it is
# the recording; from the repository's root:
#
#     sh docs/demo.sh | x -l cast -- pipe --overwrite --size 60x24 docs/demo.cast
#     x -l cast -- render --svg -o docs/demo.svg docs/demo.cast
#
# X names the x that runs the commands, when it is not the `x` on PATH.
# TERM is set so that what the commands draw does not depend on where
# this is run.
X=${X:-x}
TERM=xterm-256color
export TERM
dir=$(mktemp -d) || exit 1
cd "$dir" || exit 1

# A prompt, then TEXT a character at a time, as typed.
typed() {
	printf '\033[1;32m$\033[0m '
	text=$1
	while [ -n "$text" ]; do
		rest=${text#?}
		printf '%s' "${text%"$rest"}"
		text=$rest
		sleep 0.04
	done
	sleep 0.4
	printf '\r\n'
}

# The words typed as `x -l cast -- WORDS` and run, the output's lines
# ended as a terminal ends them.
run() {
	typed "x -l cast -- $*"
	"$X" -l cast -- "$@" | lines
	sleep 1
}

lines() {
	cr=$(printf '\r')
	while IFS= read -r line; do printf '%s\r\n' "${line%"$cr"}"; done
}

sleep 0.5
run rec -c cal month.cast
run play month.cast
run render --svg -o month.svg month.cast
typed "ls"
ls | lines
printf '\033[1;32m$\033[0m '
sleep 2

cd / && rm -rf "$dir"
