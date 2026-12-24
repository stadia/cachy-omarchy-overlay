#!/usr/bin/env bash
# Lock before suspend, and the internal display recovery at login. The sleep
# signal, logind and the shell are all fakes: nothing here can suspend or lock
# the machine running the tests.
set -uo pipefail
REPO_ROOT="${REPO_ROOT:?}"
source "$REPO_ROOT/tests/lib/assert.sh"

src=${COO_OMARCHY_GIT:-$REPO_ROOT/build/omarchy}
[[ -d $src ]] || { echo "skip: 업스트림 클론 없음"; exit 0; }
stage=$COO_TEST_SANDBOX/pkg
bash "$REPO_ROOT/packages/cachy-omarchy-shell/stage-upstream.sh" "$src" "$stage" \
  "$REPO_ROOT/overlay/defaults"
root=$stage/usr/share/cachy-omarchy/upstream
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
printf '#!/usr/bin/env bash\nprintf "notify %%s\\n" "$*" >>"$FAKE_LOG"\n' >"$fake/omarchy-notification-send"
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

export FAKE_REPLY=ok FAKE_STATUS='{"secure":true,"requested":true}'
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
