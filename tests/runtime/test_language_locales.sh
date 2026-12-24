#!/usr/bin/env bash
# 패치 0006: 로케일 생성기를 싣지 않으므로 omarchy-language 는 이미 생성된 로케일의
# 언어만 목록에 내고, 다른 언어를 고르면 만드는 방법을 알린다.
set -uo pipefail
REPO_ROOT="${REPO_ROOT:?}"
source "$REPO_ROOT/tests/lib/assert.sh"
source "$REPO_ROOT/lib/runtime.sh"

pkgroot=$COO_TEST_SANDBOX/pkgroot
if ! coo_extract_pkg "$pkgroot"; then
  printf 'FAIL: shell 패키지 아티팩트가 없다 — bin/build-packages 먼저\n'
  exit 1
fi
root=$(coo_upstream_root "$pkgroot")
home=$COO_TEST_SANDBOX/home
fake=$COO_TEST_SANDBOX/bin
mkdir -p "$home" "$fake"
printf '#!/usr/bin/env bash\nprintf "C\\nPOSIX\\nen_US.utf8\\nko_KR.utf8\\n"\n' >"$fake/locale"
for c in sudo pkexec; do
  printf '#!/usr/bin/env bash\necho %s >>"%s/root-calls"\nexit 127\n' "$c" "$COO_TEST_SANDBOX" >"$fake/$c"
done
printf '#!/usr/bin/env bash\n' >"$fake/omarchy-notification-send"
chmod +x "$fake/"*

language() {
  env -u XDG_CONFIG_HOME -u HYPRLAND_INSTANCE_SIGNATURE HOME="$home" OMARCHY_PATH="$root" \
    PATH="$fake:$root/bin:/usr/bin" "$root/bin/omarchy-language" "$@" </dev/null
}

assert_eq "$(language list | cut -f2 | paste -sd' ')" "en ko" "목록에는 생성된 로케일의 언어만 나온다"
assert_eq "$(language list | awk -F'\t' '{print NF}' | sort -u)" "3" "목록의 열 형식은 메뉴가 읽는 그대로다"

err=$(language da 2>&1); rc=$?
assert_eq "$rc" "1" "생성되지 않은 로케일은 실패한다"
assert_contains "$err" "da_DK.UTF-8 UTF-8" "/etc/locale.gen 에 넣을 줄을 알린다"
assert_contains "$err" "locale-gen" "로케일 생성 명령을 알린다"
[[ -e $COO_TEST_SANDBOX/root-calls ]] && x=1 || x=0
assert_eq "$x" "0" "없는 생성기를 root 로 부르지 않는다"
[[ -e $home/.config/omarchy/language ]] && x=1 || x=0
assert_eq "$x" "0" "실패하면 언어 선택을 저장하지 않는다"

language en >/dev/null 2>&1; rc=$?
assert_eq "$rc" "0" "생성된 로케일로는 바뀐다"
assert_eq "$(cat "$home/.config/omarchy/language" 2>/dev/null)" "en" "선택이 저장된다"

exit "$ASSERT_FAILURES"
