#!/usr/bin/env bash
# The systemd user units this package turns on by default (SPEC §17 "User
# units"). Each one is a verbatim upstream unit; the list is closed.
set -uo pipefail
REPO_ROOT="${REPO_ROOT:?}"
source "$REPO_ROOT/tests/lib/assert.sh"

src=${COO_OMARCHY_GIT:-$REPO_ROOT/build/omarchy}
[[ -d $src ]] || { echo "skip: 업스트림 클론 없음"; exit 0; }

stage=$COO_TEST_SANDBOX/pkg
bash "$REPO_ROOT/packages/cachy-omarchy-shell/stage-upstream.sh" "$src" "$stage" \
  "$REPO_ROOT/overlay/defaults"
units=$stage/usr/lib/systemd/user

expected='graphical-session-pre.target.wants/omarchy-recover-internal-monitor.service
graphical-session.target.wants/omarchy-sleep-lock.service
omarchy-recover-internal-monitor.service
omarchy-sleep-lock.service'
assert_eq "$(cd "$units" 2>/dev/null && find . ! -type d | sed 's#^\./##' | LC_ALL=C sort)" "$expected" \
  "the package ships and enables exactly the listed user units"
[[ -e $stage/usr/lib/systemd/system || -e $stage/etc ]] && x=1 || x=0
assert_eq "$x" "0" "no system unit and nothing under /etc"

for unit in omarchy-sleep-lock omarchy-recover-internal-monitor; do
  f=$units/$unit.service
  assert_file_exists "$f" "unit: $unit"
  [[ -f $f ]] || continue
  cmp -s "$src/default/systemd/user/$unit.service" "$f" && x=0 || x=1
  assert_eq "$x" "0" "verbatim: $unit"
  # Enabled in the target upstream installs it to, through a link that resolves.
  target=$(sed -n 's/^WantedBy=//p' "$f")
  link=$units/$target.wants/$unit.service
  assert_eq "$(readlink -f "$link")" "$(readlink -f "$f")" "$unit is wanted by $target"
  exec_path=$(sed -n 's/^ExecStart=\([^ ]*\).*/\1/p' "$f")
  [[ -x $stage$exec_path ]] && x=0 || x=1
  assert_eq "$x" "0" "$unit runs a command the package ships: $exec_path"
done

exit "$ASSERT_FAILURES"
