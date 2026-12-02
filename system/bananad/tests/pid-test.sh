#!/bin/sh
# bananad's pid ownership, tested without the handheld: ui_pid()'s cache through the --selftest hook. The scratch
# directory stands in for /proc: a numeric directory and its comm file are a process. What is checked is the reuse
# rule -- after the menu dies its number can belong to another program, and a cached number must not be handed out
# (SIGUSR1/SIGUSR2 would kill it) -- and that a restarted menu is found again.
#   system/bananad/tests/pid-test.sh
set -e
[ -f /usr/include/alsa/asoundlib.h ] || { echo "pid-test: skipped (no libasound headers)"; [ -z "${BANANA_STRICT:-}" ] || { echo "pid-test: FAIL (BANANA_STRICT is set)"; exit 1; }; exit 0; }
HERE=$(cd "$(dirname "$0")/.." && pwd)
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT INT TERM
cc -O2 -Wall -Wextra -Wno-unused-parameter -Werror -o "$W/bananad" "$HERE/bananad.c" -lasound -lm

out=$("$W/bananad" --selftest pid "$W")
printf '%s\n' "$out"
fail=0
want() { printf '%s\n' "$out" | grep -qxF "$1" || { echo "FAIL: wanted \"$1\"" >&2; fail=1; }; }
want 'pid found: 1'
want 'pid reused: 1'
want 'pid restarted: 1'
[ "$fail" = 0 ] && echo "pid-test: all checks passed"
exit "$fail"
