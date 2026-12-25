#!/usr/bin/env bash
# The app grid's version list, with data directories written with and without a
# trailing slash (patch 0011). pacman is a fake that prints normalized paths, as
# the real one does.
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

data=$COO_TEST_SANDBOX/data fake=$COO_TEST_SANDBOX/fake
mkdir -p "$data/applications" "$fake"
: >"$data/applications/one.desktop"
: >"$data/applications/two.desktop"
cat >"$fake/pacman" <<'P'
#!/bin/bash
shift
for f; do printf '%s is owned by pkg 1:2.4.0-3\n' "$(realpath -s "$f")"; done
P
chmod +x "$fake/pacman"

for dir in "$data" "$data/"; do
  out=$(XDG_DATA_DIRS=$dir PATH="$fake:/usr/bin" "$root/bin/omarchy-launch-versions" 2>&1)
  assert_eq "$out" $'one\t2.4.0\ntwo\t2.4.0' "versions are listed for ${dir#"$COO_TEST_SANDBOX"}"
done

[[ $ASSERT_FAILURES -eq 0 ]]
