#!/usr/bin/env bash
# The idle screensaver without its optional parts: ttfx (AUR) and the user's
# branding text. The terminal, ttfx, the compositor and pkill are all fakes.
set -uo pipefail
REPO_ROOT="${REPO_ROOT:?}"
source "$REPO_ROOT/tests/lib/assert.sh"

# The built package, so that patch 0008 is part of what runs.
source "$REPO_ROOT/lib/runtime.sh"
stage=$COO_TEST_SANDBOX/pkg
if ! coo_extract_pkg "$stage"; then
  printf 'FAIL: no shell package artifact; run bin/build-packages first\n'
  exit 1
fi
root=$(coo_upstream_root "$stage")
assert_file_exists "$root/bin/omarchy-launch-screensaver" "launcher is staged"
assert_file_exists "$root/bin/omarchy-screensaver" "screensaver is staged"
default_text=$root/default/cachy-omarchy/screensaver.txt
assert_eq "$(cat "$default_text")" "$(<"$REPO_ROOT/overlay/defaults/screensaver.txt")" "default text is staged"

fake=$COO_TEST_SANDBOX/fake
with_ttfx=$COO_TEST_SANDBOX/with-ttfx
mkdir -p "$fake" "$with_ttfx"
export FAKE_LOG=$COO_TEST_SANDBOX/calls
# Absolute shebang: the launcher runs without /usr/bin in PATH.
fake() { printf '#!/bin/bash\n%s\n' "$2" >"$1"; chmod +x "$1"; }
fake "$with_ttfx/ttfx" 'printf "ttfx %s\n" "$*" >>"$FAKE_LOG"'
# An unsupported terminal ends the launcher right after it asked for one.
fake "$fake/xdg-terminal-exec" 'printf "terminal\n" >>"$FAKE_LOG"; echo none.desktop'
fake "$fake/omarchy-notification-send" 'exit 0'
fake "$fake/omarchy-hyprland-monitor-focused" 'echo FAKE-1'
fake "$fake/hyprctl" 'exit 1'
# The real one would close a screensaver running on this machine.
fake "$fake/pkill" 'exit 0'

# launch <PATH prefix>: /usr/bin stays out, so an installed ttfx cannot leak in.
launch() {
  : >"$FAKE_LOG"
  OMARCHY_PATH=$root PATH="$1$fake:$root/bin" \
    "$root/bin/omarchy-launch-screensaver" force >/dev/null 2>&1
  rc=$?
  log=$(<"$FAKE_LOG")
}
fake "$fake/pgrep" 'exit 1'
launch ""
assert_eq "$rc" "1" "without ttfx the launcher fails"
assert_eq "$log" "" "without ttfx no terminal is opened"
launch "$with_ttfx:"
assert_eq "$log" "terminal" "with ttfx the launcher goes on to the terminal"

# The body loops for as long as it has focus. pgrep holds the first pass until
# ttfx was called; hyprctl then reports no focus, which ends it.
fake "$fake/pgrep" 'for _ in {1..100}; do [[ -s $FAKE_LOG ]] && exit 0; sleep 0.02; done; exit 0'
body() {
  : >"$FAKE_LOG"
  OMARCHY_PATH=$root PATH="$with_ttfx:$fake:$root/bin:/usr/bin" \
    timeout 10 "$root/bin/omarchy-screensaver" </dev/null >/dev/null 2>&1
  rc=$?
  log=$(<"$FAKE_LOG")
}
text=$HOME/.config/omarchy/branding/screensaver.txt

body
assert_eq "$rc" "0" "no branding text: ends cleanly"
assert_contains "$log" "ttfx -i $default_text " "no branding text: draws the packaged text"

mkdir -p "${text%/*}"
: >"$text"
body
assert_contains "$log" "ttfx -i $default_text " "empty branding text: draws the packaged text"

printf 'mine\n' >"$text"
body
assert_contains "$log" "ttfx -i $text " "the user's branding text wins"

[[ $ASSERT_FAILURES -eq 0 ]]
