#!/usr/bin/env bash
# The idle screensaver: since Omarchy 4.6 a native program from our own
# cachy-omarchy-screensaver package. The launcher only execs it, and the shell
# stops it by the same path. Rendering is checked headless, without a compositor.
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
# shellcheck disable=SC1091
source "$REPO_ROOT/bin/package-names.sh"
coo_current_artifacts "$REPO_ROOT" || exit 1
ss=$COO_TEST_SANDBOX/ss
mkdir -p "$ss"
if ! bsdtar -xf "${COO_BUILD_DIR:-$REPO_ROOT/build}/$COO_SCREENSAVER_ARTIFACT" -C "$ss"; then
  printf 'FAIL: no screensaver package artifact; run bin/build-packages first\n'
  exit 1
fi

program=/usr/lib/omarchy-screensaver/omarchy-screensaver
assert_contains "$(<"$root/bin/omarchy-launch-screensaver")" "exec $program " \
  "the launcher execs the packaged program"
assert_contains "$(<"$root/shell/plugins/services/idle/Service.qml")" "${program#/}" \
  "the idle service stops the program at that path"
[[ -x $ss$program ]] && x=yes || x=no
assert_eq "$x" "yes" "the screensaver package installs that path"

# A blank text would leave the screen empty.
[[ $(<"$REPO_ROOT/overlay/defaults/screensaver.txt") == *[![:space:]]* ]] && drawable=yes || drawable=no
assert_eq "$drawable" "yes" "default text is not blank"

out=$("$ss$program" --headless --frames 200 --effect print --cols 90 --rows 20 --seed 1 2>&1)
assert_eq "$?" "0" "the program renders headless"
assert_contains "$out" "non_space=" "the render reports what it drew"
[[ $out == *"non_space=0 "* ]] && empty=yes || empty=no
assert_eq "$empty" "no" "the render is not empty"

# The user's text wins; one with nothing to draw falls back to the bundled one.
render() { "$ss$program" --headless --frames 200 --effect print --cols 90 --rows 20 --seed 1 2>&1; }
text=$HOME/.config/omarchy/branding/screensaver.txt
mkdir -p "${text%/*}"
printf 'mine\n' >"$text"
mine=$(render)
[[ -n $mine && $mine != "$out" ]] && x=yes || x=no
assert_eq "$x" "yes" "the user's branding text is drawn"
for blank in '' '\n' ' \t\n\n'; do
  printf "$blank" >"$text"
  assert_eq "$(render)" "$out" "blank branding text '$blank' draws the bundled text"
done

[[ $ASSERT_FAILURES -eq 0 ]]
