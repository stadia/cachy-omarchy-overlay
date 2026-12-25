#!/usr/bin/env bash
# An installed browser can be made the default although the bundled-extension
# helper is not staged (patch 0010). The browsers, xdg-settings and the terminal
# are fakes.
set -uo pipefail
REPO_ROOT="${REPO_ROOT:?}"
source "$REPO_ROOT/tests/lib/assert.sh"
source "$REPO_ROOT/lib/runtime.sh"

stage=$COO_TEST_SANDBOX/pkg
if ! coo_extract_pkg "$stage"; then
  printf 'FAIL: no shell package artifact; run bin/build-packages first\n'
  exit 1
fi
root=$(coo_upstream_root "$stage")

fake=$COO_TEST_SANDBOX/fake
mkdir -p "$fake"
export FAKE_LOG=$COO_TEST_SANDBOX/calls
fake() { printf '#!/bin/bash\n%s\n' "$2" >"$fake/$1"; chmod +x "$fake/$1"; }
for b in chromium google-chrome-stable brave firefox; do fake "$b" 'exit 0'; done
fake xdg-settings 'printf "%s\n" "$*" >>"$FAKE_LOG"'
fake omarchy-launch-floating-terminal-with-presentation 'printf "terminal %s\n" "$*" >>"$FAKE_LOG"'
fake omarchy-notification-send 'exit 0'

# choose <browser>: only the fakes and the packaged helpers come before /usr/bin.
choose() {
  : >"$FAKE_LOG"
  OMARCHY_PATH=$root PATH="$fake:$root/bin:/usr/bin" "$root/bin/omarchy-default-browser" "$1" >/dev/null 2>&1
  rc=$?
  log=$(<"$FAKE_LOG")
}
while read -r browser desktop; do
  choose "$browser"
  assert_eq "$rc:$log" "0:set default-web-browser $desktop" "$browser becomes the default"
done <<'L'
chromium chromium.desktop
chrome google-chrome.desktop
brave brave-browser.desktop
firefox firefox.desktop
L

# With the helper present upstream's step still runs.
fake omarchy-install-browser-extensions '[[ $1 != --check ]] || exit 1; printf "extensions %s\n" "$1" >>"$FAKE_LOG"'
choose chromium
assert_eq "$rc:$log" $'0:extensions chromium\nset default-web-browser chromium.desktop' "a staged helper is still used"

[[ $ASSERT_FAILURES -eq 0 ]]
