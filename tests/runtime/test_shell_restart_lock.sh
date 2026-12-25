#!/usr/bin/env bash
# omarchy-restart-shell 은 세션이 잠긴 동안 셸을 죽이면 안 된다. 계약(허용 목록): 스키마가
# 온전한(locked/secure/requested 세 키가 다 있는) "unlocked" 응답, 그리고 보존할
# 락이 확실히 없는 두 경우("is not running" = 셸 미실행, "Target not found." =
# lock 플러그인 부재)만 진행한다. 기동 중·무응답·알 수 없는 오류·파싱 불가·키 누락은
# 전부 안전하게 거부한다. 진행할 때는 Hyprland 에 닿는지 확인한 뒤 정상 종료
# (quickshell kill) 하고 Hyprland 가 omarchy-launch-shell 을 띄운다 — TERM 으로
# 죽이면 감독자가 되살려 이중 기동하기 때문이다.
# 실제 quickshell/hyprlock/Hyprland 는 전혀 건드리지 않는다 — omarchy-shell,
# quickshell, hyprctl, pgrep 을 모두 스텁으로 교체한다.
set -uo pipefail
REPO_ROOT="${REPO_ROOT:?}"
source "$REPO_ROOT/tests/lib/assert.sh"

W="$REPO_ROOT/overlay/compat/bin/omarchy-restart-shell"
assert_file_exists "$W" "래퍼 존재"

fake="$COO_TEST_SANDBOX/restart-lock"
stub="$fake/stub"
calls="$fake/calls.log"
mkdir -p "$fake/upstream/shell" "$stub"
: > "$fake/upstream/shell/shell.qml"
: > "$fake/upstream/shell/restart-cover.qml"
: > "$calls"

# 가짜 omarchy-shell: "lock status" 에는 $STUB_LOCK_JSON(stdout)·$STUB_LOCK_ERR
# (stderr)·$STUB_LOCK_EXIT 를, "shell ping" 에는 ok 를 돌려준다.
cat > "$stub/omarchy-shell" <<'STUB'
#!/usr/bin/env bash
printf 'omarchy-shell %s\n' "$*" >> "$COO_CALL_LOG"
if [[ $1 == lock && $2 == status ]]; then
  printf '%s' "${STUB_LOCK_JSON:-}"
  printf '%s' "${STUB_LOCK_ERR:-}" >&2
  exit "${STUB_LOCK_EXIT:-0}"
fi
echo ok
STUB
# kill 은 한 번만 성공하고(살아 있던 셸) 그 다음은 실패한다(더 없음).
cat > "$stub/quickshell" <<'STUB'
#!/usr/bin/env bash
printf 'quickshell %s\n' "$*" >> "$COO_CALL_LOG"
[[ -e $COO_CALL_LOG.killed ]] && exit 1
: > "$COO_CALL_LOG.killed"
exit 0
STUB
# STUB_HYPR_FAIL=monitors|dispatch 로 해당 호출만 실패시킨다.
cat > "$stub/hyprctl" <<'STUB'
#!/usr/bin/env bash
printf 'hyprctl %s\n' "$*" >> "$COO_CALL_LOG"
if [[ $1 == -j && ${STUB_HYPR_FAIL:-} == monitors ]] || [[ $1 == dispatch && ${STUB_HYPR_FAIL:-} == dispatch ]]; then
  echo "hyprctl stub failure" >&2
  exit 1
fi
STUB
# STUB_PGREP_ALIVE=1 이면 옛 인스턴스가 끝내 안 죽는다.
cat > "$stub/pgrep" <<'STUB'
#!/usr/bin/env bash
[[ ${STUB_PGREP_ALIVE:-0} == 1 ]]
STUB
chmod +x "$stub"/*
cp "$stub/omarchy-shell" "$fake/omarchy-shell.ok"

run_restart() {
  : > "$calls"; rm -f "$calls.killed"
  WAYLAND_DISPLAY="${STUB_WAYLAND:-}" PATH="$stub:$PATH" \
    COO_OMARCHY_PATH="$fake/upstream" \
    COO_CALL_LOG="$calls" \
    COO_EXIT_WAIT=1 COO_READY_WAIT=1 \
    STUB_LOCK_JSON="${1:-}" \
    STUB_LOCK_ERR="${3:-}" \
    STUB_LOCK_EXIT="${2:-0}" \
    STUB_HYPR_FAIL="${STUB_HYPR_FAIL:-}" STUB_PGREP_ALIVE="${STUB_PGREP_ALIVE:-0}" \
    "$W"
}

killed() { grep -q '^quickshell kill' "$calls"; }
launched() { grep -qF 'hyprctl dispatch hl.dsp.exec_cmd("omarchy-launch-shell")' "$calls"; }

refuses() {
  local label=$1 json=$2 exit_code=$3 err=${4:-} out code k l
  out=$(run_restart "$json" "$exit_code" "$err" 2>&1); code=$?
  assert_eq "$code" "1" "$label → exit 1"
  assert_contains "$out" "Refusing to restart the shell" "$label → 거부 메시지"
  killed && k=1 || k=0
  assert_eq "$k" "0" "$label → quickshell kill 미호출"
  launched && l=1 || l=0
  assert_eq "$l" "0" "$label → 재기동 미요청"
}

proceeds() {
  local label=$1 json=$2 exit_code=$3 err=${4:-} out code k l
  out=$(run_restart "$json" "$exit_code" "$err" 2>&1); code=$?
  assert_eq "$code" "0" "$label → exit 0"
  killed && k=1 || k=0
  assert_eq "$k" "1" "$label → quickshell kill 로 정상 종료"
  launched && l=1 || l=0
  assert_eq "$l" "1" "$label → Hyprland 에 omarchy-launch-shell 재기동 요청"
}

refuses "secure:true" '{"locked":true,"secure":true,"requested":false}' 0
refuses "requested:true" '{"locked":true,"secure":false,"requested":true}' 0
refuses "locked 만 true" '{"locked":true,"secure":false,"requested":false}' 0
refuses "파싱 불가" 'not json' 0
# {} 는 스키마 불완전: 세 키를 모두 요구하지 않으면 fail-open 이 된다.
refuses "{}" '{}' 0
# 셸이 기동 중이면 락 서비스가 아직 로드 중일 수 있다.
refuses "not ready" '' 1 'omarchy-shell is not ready'

proceeds "잠기지 않음" '{"locked":false,"secure":false,"requested":false}' 0
proceeds "셸 미실행" '' 1 'omarchy-shell is not running'
proceeds "lock 서비스 부재" '' 1 'Target not found.'
# 허용 목록 밖은 전부 거부 — 잠긴 채 멈춘 셸, 명령 부재, 업스트림의 새 오류 문구.
refuses "IPC 무응답" '' 1 'omarchy-shell is not responding'
refuses "명령 부재(127)" '' 127 'omarchy-shell: command not found'
refuses "알 수 없는 오류" '' 1 'Something new went wrong'
refuses "오류 문구 없는 nonzero" '' 1 ''

# 순서: 종료가 재기동보다 먼저다.
run_restart '{"locked":false,"secure":false,"requested":false}' 0 >/dev/null 2>&1
kill_line=$(grep -n '^quickshell kill' "$calls" | head -1 | cut -d: -f1)
launch_line=$(grep -n '^hyprctl dispatch' "$calls" | head -1 | cut -d: -f1)
assert_eq "$(( kill_line < launch_line ? 1 : 0 ))" "1" "정상 종료가 재기동보다 먼저다"
assert_contains "$(grep '^quickshell kill' "$calls" | head -1)" "-p $fake/upstream/shell --any-display" "kill 은 이 트리의 셸만 겨냥한다"

# OMARCHY_PATH 가 없는 곳을 가리키면 조용히 성공하지 말고 무엇이 없는지 말한다.
out=$(COO_OMARCHY_PATH=/nonexistent "$W" 2>&1); code=$?
assert_eq "$code" "1" "잘못된 OMARCHY_PATH → exit 1"
assert_contains "$out" "shell.qml" "오류가 무엇이 없는지 말해준다"

# Hyprland 에 닿지 못하면 셸을 죽이기 전에 멈춘다(죽인 뒤엔 되살릴 수 없다).
unlocked='{"locked":false,"secure":false,"requested":false}'
out=$(STUB_HYPR_FAIL=monitors run_restart "$unlocked" 0 2>&1); code=$?
assert_eq "$code" "1" "Hyprland 에 못 닿으면 exit 1"
assert_contains "$out" "hyprctl stub failure" "hyprctl 의 오류를 그대로 전한다"
killed && k=1 || k=0
assert_eq "$k" "0" "Hyprland 에 못 닿으면 셸을 죽이지 않는다"

# 기동 요청이 실패하면 성공으로 보고하지 않는다.
out=$(STUB_HYPR_FAIL=dispatch run_restart "$unlocked" 0 2>&1); code=$?
assert_eq "$code" "1" "dispatch 실패 → exit 1"
assert_contains "$out" "hyprctl stub failure" "dispatch 오류를 그대로 전한다"

# 옛 인스턴스가 끝내 안 죽으면 새로 띄우지 않는다(already running 거짓 성공 방지).
out=$(STUB_PGREP_ALIVE=1 run_restart "$unlocked" 0 2>&1); code=$?
assert_eq "$code" "1" "옛 인스턴스가 남으면 exit 1"
assert_contains "$out" "종료되지 않았다" "원인을 말한다"
launched && l=1 || l=0
assert_eq "$l" "0" "옛 인스턴스가 남으면 재기동을 요청하지 않는다"

# 새 셸이 ping 에 끝내 안 답하면 성공이라 하지 않는다.
cat > "$stub/omarchy-shell" <<'STUB'
#!/usr/bin/env bash
if [[ $1 == lock && $2 == status ]]; then printf '{"locked":false,"secure":false,"requested":false}'; exit 0; fi
exit 1
STUB
out=$(run_restart "" 0 2>&1); code=$?
assert_eq "$code" "1" "ping 무응답 → exit 1"
assert_contains "$out" "did not become ready" "준비되지 않았다고 말한다"

cp "$fake/omarchy-shell.ok" "$stub/omarchy-shell"
# 멈춘 셸은 lock status 에 답하지 못한다. 컴포지터가 "안 잠김"(exit 1)이라고
# 확답할 때만 진행한다. 0=잠김, 2=판정 불가, 127=헬퍼 없음은 전부 거부한다.
cat > "$stub/omarchy-hyprland-session-locked" <<'STUB'
#!/usr/bin/env bash
exit "${STUB_SESSION_LOCKED:-2}"
STUB
chmod +x "$stub/omarchy-hyprland-session-locked"
for c in 0 2 127; do
  STUB_SESSION_LOCKED=$c refuses "무응답 + 컴포지터 판정 $c" '' 1 'omarchy-shell is not responding'
done
export STUB_SESSION_LOCKED=1
refuses "기동 중은 컴포지터가 안 잠김이어도 거부" '' 1 'omarchy-shell is not ready'
# 컴포지터 확답은 무응답에만 쓴다. 뒤의 ping 은 이 스텁이 ok 를 돌려준다.
proceeds "무응답 + 컴포지터 안 잠김" '' 1 'omarchy-shell is not responding'
unset STUB_SESSION_LOCKED

# 종료 요청에 답하지 않는 셸은 감독자를 먼저 세우고 SIGKILL 한다.
launcher="$fake/omarchy-launch-shell"
cat > "$launcher" <<'STUB'
#!/usr/bin/env bash
sleep 60 &
echo $! > "$1"
wait
sleep 60
STUB
chmod +x "$launcher"
( "$launcher" "$fake/shell.pid" >/dev/null 2>&1 & echo $! > "$fake/launcher.pid" )
for _ in {1..50}; do [[ -s $fake/shell.pid ]] && break; sleep 0.1; done
frozen=$(<"$fake/shell.pid") supervisor=$(<"$fake/launcher.pid")
cat > "$stub/pgrep" <<'STUB'
#!/usr/bin/env bash
printf 'pgrep %s\n' "$*" >> "$COO_CALL_LOG"
# 진짜 pgrep -f 는 좀비(cmdline 이 빔)를 찾지 않는다. CI 컨테이너의 PID 1 은 고아를
# 거두지 않아 kill -0 은 죽은 프로세스에도 성공한다.
[[ -n ${STUB_FROZEN_PID:-} ]] && grep -q . "/proc/$STUB_FROZEN_PID/cmdline" 2>/dev/null && { echo "$STUB_FROZEN_PID"; exit 0; }
[[ ${STUB_PGREP_ALIVE:-0} == 1 ]]
STUB
out=$(STUB_FROZEN_PID=$frozen run_restart "$unlocked" 0 2>&1); code=$?
assert_eq "$code" "0" "멈춘 셸 → 강제 종료 후 재기동"
grep -q . "/proc/$frozen/cmdline" 2>/dev/null && a=1 || a=0
assert_eq "$a" "0" "멈춘 셸이 죽었다"
grep -q . "/proc/$supervisor/cmdline" 2>/dev/null && a=1 || a=0
assert_eq "$a" "0" "감독자도 멈췄다"
launched && l=1 || l=0
assert_eq "$l" "1" "강제 종료 뒤 재기동 요청"
kill "$frozen" "$supervisor" 2>/dev/null
# 가림막(.../shell/restart-cover.qml)이 셸로 세어지면 안 된다.
pattern=$(grep '^pgrep' "$calls" | head -1); pattern=${pattern#pgrep -f }
printf 'quickshell -n -p %s\n' "$fake/upstream/shell" | grep -qE "$pattern" && a=1 || a=0
assert_eq "$a" "1" "pgrep 패턴이 셸에 맞는다"
printf 'quickshell -n -p %s\n' "$fake/upstream/shell/restart-cover.qml" | grep -qE "$pattern" && a=1 || a=0
assert_eq "$a" "0" "pgrep 패턴이 가림막에는 맞지 않는다"

# 가림막: 셸을 죽이기 전에 띄우고, 끝나면 소켓에 reveal 을 쓴다.
cat > "$stub/quickshell" <<'STUB'
#!/usr/bin/env bash
printf 'quickshell %s\n' "$*" >> "$COO_CALL_LOG"
[[ $1 == kill ]] || exit 0
[[ -e $COO_CALL_LOG.killed ]] && exit 1
: > "$COO_CALL_LOG.killed"
STUB
cat > "$stub/socat" <<'STUB'
#!/usr/bin/env bash
printf 'socat %s %s\n' "$(cat)" "$*" >> "$COO_CALL_LOG"
STUB
chmod +x "$stub/socat"
STUB_WAYLAND=wayland-test XDG_RUNTIME_DIR="$fake" HYPRLAND_INSTANCE_SIGNATURE=sig run_restart "$unlocked" 0 >/dev/null 2>&1
cover_line=$(grep -n 'restart-cover.qml' "$calls" | grep quickshell | head -1 | cut -d: -f1)
kill_line=$(grep -n '^quickshell kill' "$calls" | head -1 | cut -d: -f1)
assert_eq "$(( ${cover_line:-999} < ${kill_line:-0} ? 1 : 0 ))" "1" "가림막이 종료보다 먼저 뜬다"
assert_contains "$(grep '^socat' "$calls")" "socat reveal - UNIX-CONNECT:$fake/hypr/sig/restart-cover.sock" "끝나면 가림막을 걷는다"
run_restart "$unlocked" 0 >/dev/null 2>&1
grep -q 'restart-cover' "$calls" && a=1 || a=0
assert_eq "$a" "0" "화면이 없으면 가림막을 띄우지 않는다"

out=$("$W" --help 2>&1); code=$?
assert_eq "$code" "0" "--help → exit 0"
assert_contains "$out" "omarchy-restart-shell" "--help 가 사용법을 안내한다"
out=$("$W" --bogus 2>&1); code=$?
assert_eq "$code" "1" "알 수 없는 인자 → exit 1"

exit "$ASSERT_FAILURES"
