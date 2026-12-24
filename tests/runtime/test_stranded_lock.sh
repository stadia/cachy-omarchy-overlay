#!/usr/bin/env bash
# A shell that died with the session locked: the helper that tells the next one
# whether to take the lock over. Hyprland, pgrep and the shell are all fakes.
set -uo pipefail
REPO_ROOT="${REPO_ROOT:?}"
source "$REPO_ROOT/tests/lib/assert.sh"

# The built package, so that patch 0009 is part of what runs.
source "$REPO_ROOT/lib/runtime.sh"
stage=$COO_TEST_SANDBOX/pkg
if ! coo_extract_pkg "$stage"; then
  printf 'FAIL: no shell package artifact; run bin/build-packages first\n'
  exit 1
fi
root=$(coo_upstream_root "$stage")
helper=$root/bin/omarchy-hyprland-session-lock-stranded
assert_file_exists "$helper" "stranded-lock helper is staged"
[[ -f $helper ]] || exit "$ASSERT_FAILURES"

fake=$COO_TEST_SANDBOX/fake
mkdir -p "$fake"
export XDG_RUNTIME_DIR=$COO_TEST_SANDBOX/run HYPRLAND_INSTANCE_SIGNATURE=test
mkdir -p "$XDG_RUNTIME_DIR"
export FAKE_OPTION=$COO_TEST_SANDBOX/option FAKE_LOG=$COO_TEST_SANDBOX/calls
export FAKE_NOTES=$COO_TEST_SANDBOX/notes FAKE_COUNT=$COO_TEST_SANDBOX/count
# FAKE_OPTION holds misc:allow_session_lock_restore; "none" gives no answer.
# FAKE_READ_FAILS=n fails the nth read, FAKE_IGNORE=<value>:<n> ignores the
# first n changes to that value.
cat >"$fake/hyprctl" <<'EOF'
#!/bin/bash
nth() { echo x >>"$FAKE_COUNT.$1"; wc -l <"$FAKE_COUNT.$1"; }
case "$*" in
  "-j monitors") echo "[{\"solitaryBlockedBy\":[$FAKE_BLOCKED]}]" ;;
  "-j getoption misc:allow_session_lock_restore")
    [[ $(<"$FAKE_OPTION") == none || $(nth read) == "${FAKE_READ_FAILS:-0}" ]] && exit 1
    echo "{\"option\":\"misc:allow_session_lock_restore\",\"bool\":$(<"$FAKE_OPTION")}" ;;
  eval*)
    [[ $* =~ allow_session_lock_restore\ =\ (true|false) ]] || exit 1
    value=${BASH_REMATCH[1]}
    echo "$value" >>"$FAKE_LOG"
    [[ ${FAKE_IGNORE%:*} == "$value" ]] && (( $(nth "$value") <= ${FAKE_IGNORE#*:} )) && exit 1
    echo "$value" >"$FAKE_OPTION" ;;
esac
EOF
# FAKE_LOCKERS: <pid>:<name> of each process, matched by the pattern as pgrep does.
cat >"$fake/pgrep" <<'EOF'
#!/bin/bash
[[ ${FAKE_PGREP_BROKEN:-0} == 1 ]] && exit 3
[[ " $* " == *" -x "* ]] || exit 2
found=1
for p in $FAKE_LOCKERS; do [[ ${p#*:} =~ ^(${!#})$ ]] && { echo "${p%%:*}"; found=0; }; done
exit $found
EOF
# The shell gets the lock only after a few questions, and only while Hyprland allows it.
cat >"$fake/omarchy-shell" <<'EOF'
#!/bin/bash
allowed=$(<"$FAKE_OPTION")
[[ $allowed == true ]] && echo x >>"$FAKE_COUNT.held"
secure=false
[[ $FAKE_SECURE == true && $allowed == true ]] && (( $(wc -l <"$FAKE_COUNT.held") > 3 )) && secure=true
echo "secure=$secure" >>"$FAKE_LOG"
echo "{\"secure\":$secure}"
EOF
printf '#!/bin/bash\necho "$*" >>"$FAKE_NOTES"\n' >"$fake/logger"
printf '#!/bin/bash\nexec /usr/bin/sleep 0.05\n' >"$fake/sleep"
chmod +x "$fake"/*

# ask <option>: the answer for shell 100, then wait until takeover is closed.
# log is what was asked of Hyprland and answered by the shell, repeats dropped.
ask() {
  printf '%s\n' "$1" >"$FAKE_OPTION"
  rm -f "$FAKE_COUNT".*; : >"$FAKE_LOG"; : >"$FAKE_NOTES"
  PATH="$fake:$root/bin:/usr/bin" timeout 10 "$helper" 100
  rc=$?
  given=$(<"$FAKE_OPTION")
  local i
  for i in {1..150}; do
    [[ -n $(ls "$XDG_RUNTIME_DIR") || ( $given == true && $1 == false && $(<"$FAKE_OPTION") == true ) ]] || break
    /usr/bin/sleep 0.1
  done
  log=$(uniq "$FAKE_LOG" | paste -sd' ')
  left=$(<"$FAKE_OPTION")
  notes=$(<"$FAKE_NOTES")
}
marker=$XDG_RUNTIME_DIR/omarchy-session-lock-restore-test
export FAKE_BLOCKED='"LOCK"' FAKE_LOCKERS=100:quickshell FAKE_SECURE=true

ask false
assert_eq "$rc:$given" "0:true" "stranded: the shell may take the lock over"
assert_eq "${log#secure=false }:$left" "true secure=false secure=true false:false" \
  "stranded: takeover stays open until the shell holds the lock, then closes"
assert_eq "$notes" "" "stranded: a recovery that works reports no problem"

FAKE_SECURE=false ask false
assert_eq "$rc:$left" "0:false" "never secure: takeover is closed again anyway"
assert_contains "$notes" "did not take the lock" "never secure: the journal says so"

ask true
assert_eq "$rc:$log:$left" "0::true" "an option the user turned on is left alone"

for locker in quickshell qs hyprlock swaylock gtklock waylock; do
  FAKE_LOCKERS="100:quickshell 200:$locker" ask false
  assert_eq "$rc:$log" "2:" "$locker is alive: undetermined, takeover stays closed"
done
FAKE_LOCKERS="100:quickshell 200:foot" ask false
assert_eq "$rc" "0" "other programs do not hold recovery up"
FAKE_PGREP_BROKEN=1 ask false
assert_eq "$rc:$log" "2:" "lockers cannot be listed: undetermined"

FAKE_BLOCKED='"WINDOWED"' ask false
assert_eq "$rc:$log" "1:" "not locked: nothing to recover"

ask none
assert_eq "$rc:$log" "2:" "option unreadable: undetermined, so the shell asks again"
assert_contains "$notes" "cannot read" "option unreadable: the journal says so"

FAKE_IGNORE=true:9 ask false
assert_eq "$rc:$left" "2:false" "option cannot be turned on: undetermined, since a refusal kills the shell"
assert_contains "$notes" "did not turn on" "option cannot be turned on: the journal says so"

FAKE_READ_FAILS=2 ask false
assert_eq "$rc:$left" "2:false" "turning on cannot be confirmed: takeover is closed again"

FAKE_IGNORE=false:2 ask false
assert_eq "$rc:$left" "0:false" "turning off fails: tried again until it is off"

# What a closer that was killed leaves behind: our option, not the user's.
echo 1 >"$marker"
ask true
assert_eq "$rc:$left" "0:false" "left on by an earlier recovery: recovers and closes it"
echo 1 >"$marker"
FAKE_BLOCKED='"WINDOWED"' ask true
assert_eq "$rc:$left" "1:false" "left on in an unlocked session: closed"

[[ $ASSERT_FAILURES -eq 0 ]]
