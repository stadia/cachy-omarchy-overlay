#!/usr/bin/env bash
# closure_check.py 가 4.6 헬퍼에서 명령이 아닌 것을 명령으로 읽지 않는지 본다.
# closure_check.py 는 Python 으로 된 업스트림 헬퍼(4.6 의 omarchy-bluetooth,
# omarchy-network-wifi 등)를 bash 로 읽지 않는다. 외부 명령은 프로세스를 띄우는
# 호출의 리스트 인자 첫 항목이다.
set -uo pipefail
REPO_ROOT="${REPO_ROOT:?}"
source "$REPO_ROOT/tests/lib/assert.sh"

fixture=$COO_TEST_SANDBOX/helper
cat >"$fixture" <<'PY'
#!/usr/bin/python3
"""Usage: helper [wait_sec]"""
import subprocess
CONTROLS = ["brightness", "gamma"]


def main(mode, args):
    subprocess.run(["nmcli", "radio"])
    run_cmd(["bluetoothctl", *args])
    subprocess.Popen(["iw", "dev"])
    bt_cmd(["list"])
    run_cmd([omarchy_bin("omarchy-network-band")])
PY
out=$(python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import closure_check as c
print(" ".join(sorted(c.python_commands(open(sys.argv[2]).read()))))' "$REPO_ROOT/tests/runtime" "$fixture" 2>&1)
assert_eq "$out" "bluetoothctl iw nmcli" "only commands passed to a process call are collected"

scan() {
  python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import closure_check as c
print(" ".join(sorted(getattr(c, sys.argv[2])(sys.stdin.read()))))' "$REPO_ROOT/tests/runtime" "$1" 2>&1
}
# A pipe in a usage message is no pipeline, and `do` is a keyword only where a
# loop body starts.
assert_eq "$(scan bash_commands <<'SH'
id=${1:?Usage: logo <claude|codex|vendor>}
local wait_ms=$(( cover + 100 )) wait_sec
for x in a b; do
  herdr-app do app.theme
done
SH
)" "herdr-app" "usage text and a 'do' argument are not commands"

# The window after `.command =` ends with the block, and an argv whose first
# element is a variable names no command.
assert_eq "$(scan qml_commands <<'QML'
function start(args) {
  ctl.command = ["omarchy-ctl"].concat(args)
}
function go() {
  runCtl(["status"])
  save.command = isText ? [root.script, "text"] : [root.script, "image"]
}
QML
)" "omarchy-ctl" "later blocks and variable-headed argv are not commands"

[[ $ASSERT_FAILURES -eq 0 ]]
