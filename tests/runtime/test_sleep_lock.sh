#!/usr/bin/env bash
# Lock before suspend, and the internal display recovery at login. The sleep
# signal, logind and the shell are all fakes: nothing here can suspend or lock
# the machine running the tests.
set -uo pipefail
REPO_ROOT="${REPO_ROOT:?}"
source "$REPO_ROOT/tests/lib/assert.sh"

# The built package, so that patch 0007 is part of what runs.
source "$REPO_ROOT/lib/runtime.sh"
stage=$COO_TEST_SANDBOX/pkg
if ! coo_extract_pkg "$stage"; then
  printf 'FAIL: no shell package artifact; run bin/build-packages first\n'
  exit 1
fi
root=$(coo_upstream_root "$stage")
monitor=$root/bin/omarchy-system-sleep-monitor
recover=$root/bin/omarchy-hw-recover-internal-monitor
assert_file_exists "$monitor" "sleep monitor is staged"
assert_file_exists "$root/bin/omarchy-system-sleep-lock" "sleep lock is staged"
assert_file_exists "$recover" "internal monitor recovery is staged"
[[ -f $monitor && -f $recover ]] || exit "$ASSERT_FAILURES"

fake=$COO_TEST_SANDBOX/fake
mkdir -p "$fake"
export FAKE_LOG=$COO_TEST_SANDBOX/calls
cat >"$fake/omarchy-shell" <<'EOF'
#!/usr/bin/env bash
printf 'shell %s\n' "$*" >>"$FAKE_LOG"
case "$*" in
  "lock lock") echo "$FAKE_REPLY" ;;
  "lock status") echo "$FAKE_STATUS" ;;
esac
EOF
# InhibitDelayMaxUSec of 1.5s leaves the helper a 0.5s budget.
printf '#!/usr/bin/env bash\necho "t 1500000"\n' >"$fake/busctl"
cat >"$fake/omarchy-notification-send" <<'EOF'
#!/usr/bin/env bash
[[ ${FAKE_NOTIFY_HANG:-0} == 1 ]] && exec sleep 8
printf 'notify %s\n' "$*" >>"$FAKE_LOG"
EOF
printf '#!/usr/bin/env bash\nprintf "retry %%s\\n" "$*" >>"$FAKE_LOG"\n' >"$fake/systemd-run"
# What Hyprland reports: LOCK in solitaryBlockedBy while any client holds a lock.
printf '#!/usr/bin/env bash\necho "[{\\"solitaryBlockedBy\\":[$FAKE_BLOCKED]}]"\n' >"$fake/hyprctl"
printf '#!/usr/bin/env bash\nexit 0\n' >"$fake/omarchy-hyprland-monitor-clamshell"
chmod +x "$fake"/*

# feed <signal line>: what dbus-monitor would print, through the real monitor.
feed() {
  : >"$FAKE_LOG"
  out=$(printf '%s\n' "$1" | OMARCHY_PATH=$root PATH="$fake:$root/bin:/usr/bin" \
    timeout 10 "$monitor" --consume 2>&1)
  rc=$?
  log=$(<"$FAKE_LOG")
}

export FAKE_BLOCKED='"WINDOWED"' FAKE_REPLY=ok FAKE_STATUS='{"secure":true,"requested":true}'
feed '   boolean true'
assert_eq "$rc" "0" "suspend: the monitor finishes, which releases the inhibitor"
assert_eq "${log%%$'\n'*}" "shell lock lock" "suspend: the lock is requested first"
assert_contains "$log" "shell lock status" "suspend: waits for the session to be secure"
[[ $log == *notify* ]] && x=1 || x=0
assert_eq "$x" "0" "suspend: a secure lock warns about nothing"

feed '   boolean false'
assert_eq "$log" "" "resume: requests no lock"

FAKE_STATUS='{"secure":false,"requested":true}'
feed '   boolean true'
assert_eq "$rc" "0" "never secure: gives up instead of holding suspend"
assert_contains "$out" "suspending without a secure lock" "never secure: the journal says so"
assert_contains "$log" "notify -u critical" "never secure: the user is told"
[[ $log == *retry* ]] && x=1 || x=0
assert_eq "$x" "0" "never secure: a delivered warning is not repeated"

# A hung shell cannot show the warning either.
start=$EPOCHSECONDS
export FAKE_NOTIFY_HANG=1
feed '   boolean true'
unset FAKE_NOTIFY_HANG
(( EPOCHSECONDS - start < 5 )) && x=0 || x=1
assert_eq "$x" "0" "hung shell: the warning does not hold the helper"
assert_contains "$log" "retry --user" "hung shell: the warning is retried by a unit of its own"
assert_contains "$log" "Restart=on-failure" "hung shell: until it is shown"
assert_contains "$log" "omarchy-notification-send -u critical" "hung shell: the retry carries the warning"

# Another locker holds the session: a second lock request would kill the shell.
FAKE_BLOCKED='"LOCK","WINDOWED"' FAKE_STATUS='{"secure":false,"requested":false}'
feed '   boolean true'
assert_eq "$rc" "0" "locked by another program: the monitor finishes"
[[ $log == *"shell lock lock"* || $log == *notify* ]] && x=1 || x=0
assert_eq "$x" "0" "locked by another program: no lock request and no warning"
FAKE_STATUS=''
feed '   boolean true'
[[ $log == *"shell lock lock"* || $log == *notify* ]] && x=1 || x=0
assert_eq "$x" "0" "locked by another program, shell not answering: still counts as locked"
FAKE_STATUS='{"secure":false,"requested":true}'
feed '   boolean true'
assert_contains "$out" "suspending without a secure lock" "the shell's own unfinished lock is still waited for"
FAKE_BLOCKED='"WINDOWED"' FAKE_STATUS='{"secure":true,"requested":true}'
feed '   boolean true'
assert_contains "$log" "shell lock lock" "after the other program unlocked: the next suspend locks again"

FAKE_REPLY=missing-pam
feed '   boolean true'
assert_contains "$out" "no lock screen is configured" "missing PAM service: the journal says so"
assert_contains "$log" "notify -u critical" "missing PAM service: the user is told"

# Internal display recovery: a laptop panel switched off while docked must come
# back when the session starts without an external display.
drm=$COO_TEST_SANDBOX/drm
mkdir -p "$drm/card1-eDP-1" "$drm/card1-DP-1"
echo connected >"$drm/card1-eDP-1/status"
toggle=$HOME/.local/state/omarchy/toggles/hypr/internal-monitor-disable.lua
mkdir -p "$(dirname "$toggle")"
run_recover() { OMARCHY_DRM_PATH=$drm PATH="$root/bin:/usr/bin" "$recover"; }

echo 'hl.monitor({ output = "eDP-1", disabled = true })' >"$toggle"
echo connected >"$drm/card1-DP-1/status"
run_recover
assert_file_exists "$toggle" "external display connected: the panel stays off"
echo disconnected >"$drm/card1-DP-1/status"
run_recover
[[ -e $toggle ]] && x=1 || x=0
assert_eq "$x" "0" "no external display: the panel is turned back on"

exit "$ASSERT_FAILURES"
