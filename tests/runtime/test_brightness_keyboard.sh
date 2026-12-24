#!/usr/bin/env bash
# omarchy-brightness-keyboard 의 분기를 brightnessctl PATH 스텁으로 고정한다.
# 이 머신은 데스크톱이라 /sys/class/leds/*kbd_backlight* 가 없다 — 실기기로
# 밟히는 것은 "장치 부재 → exit 1" 분기뿐이고, 나머지는 스텁으로 잰다.
# 헬퍼가 /sys 경로를 하드코딩하므로(오버라이드 env 없음) 장치 존재 분기는
# 이 머신에서 실측 불가다. 그 사실을 테스트가 명시적으로 기록한다.
set -uo pipefail
REPO_ROOT="${REPO_ROOT:?}"
source "$REPO_ROOT/tests/lib/assert.sh"

helper=$REPO_ROOT/packages/cachy-omarchy-shell/src/omarchy/bin/omarchy-brightness-keyboard
assert_file_exists "$helper" "업스트림 소스가 있다"

# 장치 부재 분기: 이 머신의 실제 상태. exit 1 + stderr 문구를 고정한다.
if compgen -G '/sys/class/leds/*kbd_backlight*' >/dev/null; then
  echo "note: 이 머신에 키보드 백라이트가 있다 — 부재 분기 단언을 건너뛴다"
else
  out=$(bash "$helper" up 2>&1); rc=$?
  assert_eq "$rc" "1" "장치 부재 시 exit 1"
  assert_contains "$out" "No keyboard backlight device found" "부재 메시지를 stderr 로 낸다"
fi

# 스텁 층: brightnessctl / omarchy-osd 를 가로채 인자를 기록한다.
stub=$COO_TEST_SANDBOX/stub
mkdir -p "$stub"
cat > "$stub/brightnessctl" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "brightnessctl $*" >> "$STUB_LOG"
# max/get 조회에만 값을 돌려준다: max=100, current=50.
case "${*: -1}" in
  max) echo 100 ;;
  get) echo 50 ;;
esac
exit 0
STUB
cat > "$stub/omarchy-osd" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "osd $*" >> "$STUB_LOG"
STUB
chmod +x "$stub/brightnessctl" "$stub/omarchy-osd"

# 헬퍼는 /sys/class/leds 를 직접 글롭한다. 가짜 장치를 만들 수 없으므로
# 장치 탐색 루프만 우회한 복제본으로 계산 분기를 잰다 — 복제 대상은
# 업스트림 원본이며, 바꾸는 것은 device 변수 초기화 한 줄뿐이다.
probe=$COO_TEST_SANDBOX/kbd-probe
sed 's|^device=""$|device="stub_kbd_backlight"|' "$helper" > "$probe"
# 탐색 루프가 device 를 다시 비우지 않도록, 루프 전체를 지운다.
python3 - "$probe" <<'PY'
import sys, io, re
p = sys.argv[1]
s = io.open(p, encoding='utf-8').read()
s = re.sub(r'for candidate in /sys/class/leds/\*kbd_backlight\*; do.*?\ndone\n', '', s, flags=re.S)
io.open(p, 'w', encoding='utf-8').write(s)
PY
grep -q 'device="stub_kbd_backlight"' "$probe" \
  && x=0 || x=1
assert_eq "$x" "0" "복제본이 스텁 장치를 쓴다"
grep -q '/sys/class/leds' "$probe" && x=1 || x=0
assert_eq "$x" "0" "복제본에서 장치 탐색 루프가 제거됐다"

run_probe() {
  STUB_LOG=$COO_TEST_SANDBOX/calls.log
  : > "$STUB_LOG"
  export STUB_LOG
  PATH="$stub:$PATH" bash "$probe" "$@" >/dev/null 2>&1
  cat "$STUB_LOG"
}

# max=100 → step=10, current=50.
assert_contains "$(run_probe up)" "brightnessctl -d stub_kbd_backlight set 60" "up 은 +10"
assert_contains "$(run_probe down)" "brightnessctl -d stub_kbd_backlight set 40" "down 은 -10"
assert_contains "$(run_probe cycle)" "brightnessctl -d stub_kbd_backlight set 60" "cycle 은 상한 전까지 +10"
# 4.5.0: brightnessctl -s/-r 대신 런타임 디렉터리에 직전 값을 남긴다. 잠금 화면이
# off 를 두 번 불러도 저장값이 0 으로 덮이지 않아야 한다.
export XDG_RUNTIME_DIR=$COO_TEST_SANDBOX/runtime
mkdir -p "$XDG_RUNTIME_DIR"
saved=$XDG_RUNTIME_DIR/omarchy-brightness-keyboard-stub_kbd_backlight
assert_contains "$(run_probe off)" "brightnessctl -d stub_kbd_backlight set 0" "off 는 0 으로 끈다"
assert_eq "$(cat "$saved")" "50" "off 는 직전 밝기를 저장한다"
out=$(run_probe off)
[[ $out == *" get"* ]] && x=1 || x=0
assert_eq "$x" "0" "두 번째 off 는 저장값을 다시 재지 않는다"
assert_contains "$(run_probe restore)" "brightnessctl -d stub_kbd_backlight set 50" "restore 는 저장한 밝기로 되돌린다"
[[ -e $saved ]] && x=1 || x=0
assert_eq "$x" "0" "restore 뒤 저장값을 지운다"
assert_contains "$(run_probe up)" "osd -i keyboard -p 60" "OSD 는 백분율로 부른다"
out=$(run_probe --no-osd up)
grep -q '^osd ' <<<"$out" && x=1 || x=0
assert_eq "$x" "0" "--no-osd 는 OSD 를 부르지 않는다"

exit "$ASSERT_FAILURES"
