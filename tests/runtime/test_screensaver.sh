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
[[ $(<"$default_text") == *[![:space:]]* ]] && drawable=yes || drawable=no
assert_eq "$drawable" "yes" "default text is not blank"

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

# The body loops for as long as it has focus. ttfx fails for the text named in
# FAKE_BAD ("all" for every text) and takes the focus away once it can draw.
drawn=$COO_TEST_SANDBOX/drawn
export FAKE_DRAWN=$drawn FAKE_BAD=""
fake "$with_ttfx/ttfx" 'printf "%s\n" "$2" >>"$FAKE_LOG"
[[ $FAKE_BAD != all && $2 != "$FAKE_BAD" ]] || exit 1
: >"$FAKE_DRAWN"; sleep 5'
fake "$fake/hyprctl" '[[ $1 == activewindow && ! -e $FAKE_DRAWN ]] || exit 1
echo "{\"class\":\"org.omarchy.screensaver\"}"'
body() {
  : >"$FAKE_LOG"; rm -f "$drawn"
  OMARCHY_PATH=$root PATH="$with_ttfx:$fake:$root/bin:/usr/bin" \
    timeout 4 "$root/bin/omarchy-screensaver" </dev/null >/dev/null 2>&1
  rc=$?
  log=$(head -n 5 "$FAKE_LOG")
}
text=$HOME/.config/omarchy/branding/screensaver.txt

body
assert_eq "$rc:$log" "0:$default_text" "no branding text: draws the packaged text"

mkdir -p "${text%/*}"
: >"$text"
body
assert_eq "$rc:$log" "0:$default_text" "empty branding text: draws the packaged text"

printf 'mine\n' >"$text"
body
assert_eq "$rc:$log" "0:$text" "the user's branding text wins"

# Blank, unreadable or not UTF-8: ttfx exits 1 at once.
FAKE_BAD=$text body
assert_eq "$rc:$log" "0:$text"$'\n'"$default_text" "ttfx rejects the branding text: draws the packaged text"
FAKE_BAD=all body
assert_eq "$rc:$log" "0:$text"$'\n'"$default_text" "ttfx rejects both texts: closes instead of looping"

[[ $ASSERT_FAILURES -eq 0 ]]
