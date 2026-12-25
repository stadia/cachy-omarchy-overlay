#!/usr/bin/env bash
# 패키지의 메뉴에는 눌러서 "command not found" 가 되는 행이 없어야 한다. 업스트림
# 메뉴의 절반가량은 싣지 않는 헬퍼(패키지 설치·삭제 등)를 부른다.
set -uo pipefail
REPO_ROOT="${REPO_ROOT:?}"
source "$REPO_ROOT/tests/lib/assert.sh"
source "$REPO_ROOT/lib/runtime.sh"

dest="${COO_TEST_SANDBOX:?}/menu-filter"
if ! coo_extract_pkg "$dest"; then
  printf 'FAIL: build/ 에 cachy-omarchy-shell 아티팩트가 없다 — bin/build-packages 를 먼저 돌린다\n'
  exit 1
fi
root=$(coo_upstream_root "$dest")
menu="$root/default/omarchy/omarchy-menu.jsonc"

report=$(python3 - "$menu" "$root/bin" "$REPO_ROOT/overlay/compat/bin" <<'PY'
import json, os, re, sys
menu, staged, compat = sys.argv[1:]
text = re.sub(r'(?m)^\s*//[^\n]*(\n|$)', '', open(menu).read())
items = json.loads(re.sub(r',(\s*[}\]])', r'\1', text))
have = set(os.listdir(staged)) | set(os.listdir(compat))
for key, row in items.items():
    for name in re.findall(r'omarchy-[a-z0-9-]+', row.get('action', '')):
        if name not in have:
            print(f'BROKEN {key} {name}')
for key in items:
    print(f'ROW {key}')
for key, row in items.items():
    if key.startswith('trigger.share.'):
        print(f"SHARE {key} {row.get('when', '')}")
PY
) || { printf 'FAIL: 메뉴를 읽지 못했다\n'; exit 1; }

assert_eq "$(grep -c '^BROKEN' <<<"$report")" "0" "싣지 않은 헬퍼를 부르는 행이 없다: $(grep '^BROKEN' <<<"$report" | head -5 | tr '\n' ' ')"
has_row() { grep -qx "ROW $1" <<<"$report" && echo 1 || echo 0; }
for k in trigger.share.clipboard trigger.share.file trigger.share.folder trigger.transcode \
  setup.plugin.enable setup.plugin.disable setup.plugin.add setup.plugin.clone setup.plugin.remove \
  update.process.shell system.lock; do
  assert_eq "$(has_row "$k")" "1" "$k 행이 남는다"
done
for k in install.package remove.package install.editor.vscode update.omarchy appearance.branding.about.text; do
  assert_eq "$(has_row "$k")" "0" "$k 행은 뺀다"
done
assert_contains "$(grep '^SHARE trigger.share.file ' <<<"$report")" "omarchy-cmd-present localsend" \
  "공유 행은 localsend 가 있을 때만 보인다"

# 거르는 스크립트의 compat 목록은 overlay 가 싣는 것과 같아야 한다.
listed=$(python3 -c 'import runpy,sys; print("\n".join(sorted(runpy.run_path(sys.argv[1])["COMPAT"])))' \
  "$REPO_ROOT/packages/cachy-omarchy-shell/filter-menu.py")
assert_eq "$listed" "$(ls "$REPO_ROOT/overlay/compat/bin" | sort)" "filter-menu.py 의 compat 목록"

exit "$ASSERT_FAILURES"
