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
export FAKE_OPTION=$COO_TEST_SANDBOX/option FAKE_LOG=$COO_TEST_SANDBOX/calls
# FAKE_OPTION holds misc:allow_session_lock_restore; "none" gives no answer and
# FAKE_STUCK=1 ignores a change.
cat >"$fake/hyprctl" <<'EOF'
#!/bin/bash
case "$*" in
  "-j monitors") echo "[{\"solitaryBlockedBy\":[$FAKE_BLOCKED]}]" ;;
  "-j getoption misc:allow_session_lock_restore")
    [[ $(<"$FAKE_OPTION") == none ]] && exit 1
    echo "{\"option\":\"misc:allow_session_lock_restore\",\"bool\":$(<"$FAKE_OPTION")}" ;;
  eval*)
    [[ $* =~ allow_session_lock_restore\ =\ (true|false) ]] || exit 1
    echo "${BASH_REMATCH[1]}" >>"$FAKE_LOG"
    [[ ${FAKE_STUCK:-0} == 1 ]] || echo "${BASH_REMATCH[1]}" >"$FAKE_OPTION" ;;
esac
EOF
printf '#!/bin/bash\n[[ -z $FAKE_LOCKERS ]] || printf "%%s\\n" $FAKE_LOCKERS\n' >"$fake/pgrep"
printf '#!/bin/bash\necho "{\\"secure\\":$FAKE_SECURE}"\n' >"$fake/omarchy-shell"
printf '#!/bin/bash\nexec /usr/bin/sleep 0.01\n' >"$fake/sleep"
chmod +x "$fake"/*

# ask <option>: the answer for shell 100, then the option once it has settled.
ask() {
  printf '%s\n' "$1" >"$FAKE_OPTION"; : >"$FAKE_LOG"
  PATH="$fake:$root/bin:/usr/bin" timeout 10 "$helper" 100
  rc=$?
  given=$(<"$FAKE_OPTION")
  local i
  for i in {1..150}; do
    [[ -s $FAKE_LOG && $(tail -n1 "$FAKE_LOG") == true && ${FAKE_STUCK:-0} == 0 ]] || break
    /usr/bin/sleep 0.1
  done
  log=$(paste -sd' ' "$FAKE_LOG")
}
export FAKE_BLOCKED='"LOCK"' FAKE_LOCKERS=100 FAKE_SECURE=true

ask false
assert_eq "$rc:$given" "0:true" "stranded: the shell may take the lock over"
assert_eq "$log:$(<"$FAKE_OPTION")" "true false:false" "stranded: takeover is closed again once the shell holds the lock"

FAKE_SECURE=false ask false
assert_eq "$rc:$log" "0:true false" "never secure: takeover is closed again anyway"

ask true
assert_eq "$rc:$log" "0:" "an option the user turned on is left alone"

FAKE_LOCKERS="100 200" ask false
assert_eq "$rc:$log" "2:" "another locker is alive: undetermined, takeover stays closed"

FAKE_BLOCKED='"WINDOWED"' ask false
assert_eq "$rc:$log" "1:" "not locked: nothing to recover"

ask none
assert_eq "$rc:$log" "2:" "option unreadable: undetermined, so the shell asks again"

FAKE_STUCK=1 ask false
assert_eq "$rc:$log" "1:true" "option cannot be turned on: no recovery, since a refusal kills the shell"

[[ $ASSERT_FAILURES -eq 0 ]]
