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


def run_cmd(args, **kw):
    return subprocess.run(args, **kw)


def main(mode, args):
    subprocess.run(["nmcli", "radio"])
    run_cmd(["bluetoothctl", *args])
    subprocess.Popen(args=["iw", "dev"])
    bt_cmd(["list"])
    run_cmd([omarchy_bin("omarchy-network-band")])
    cmd = ["rfkill", "list"]
    run_cmd(cmd + args)
    tool = find(mode)
    run_cmd([tool, "x"])
    run_cmd(build(mode))


def rebound(args):
    args = ["rebound-tool"]
    subprocess.run(args)


def outer(args):
    def inner():
        args = other()
        subprocess.run(args)


class Runner:
    def spawn(self, label, *argv):
        subprocess.run(argv)

    def go(self):
        self.spawn("x", "vararg-tool", "y")


def passes_on(label, argv, **kw):
    return run_cmd(argv, **kw)


passes_on("x", ["two-deep-tool"])
passes_on("x", argv=["keyword-tool"])
for each in LISTS:
    passes_on("x", each)
PY
out=$(python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import closure_check as c
found, unresolved = c.python_scan(open(sys.argv[2]).read())
print(" ".join(sorted(found)), "|", "; ".join(sorted(unresolved)))' "$REPO_ROOT/tests/runtime" "$fixture" 2>&1)
assert_eq "$out" "bluetoothctl iw keyword-tool nmcli rebound-tool rfkill two-deep-tool vararg-tool | [tool, 'x']; args; build(mode); each" \
  "commands of process calls are collected, unreadable ones reported"

# The whole scanner on a one-helper tree: what python_scan finds must reach the
# verdict. The other tests stay green if main() drops it.
tree=$COO_TEST_SANDBOX/tree repo=$COO_TEST_SANDBOX/repo
mkdir -p "$tree/usr/share/cachy-omarchy/upstream/bin" "$repo"/{overlay/defaults,overlay/hypr,docs,packages/cachy-omarchy-shell}
cat >"$tree/usr/share/cachy-omarchy/upstream/bin/omarchy-fixture" <<'PY'
#!/usr/bin/python3
import subprocess
subprocess.run(["coo-no-such-tool"])
subprocess.run([tool, "x"])
subprocess.run([omarchy_bin("omarchy-fixture-missing")])
PY
echo '{}' >"$repo/overlay/defaults/shell.json"
# No root names the helper: a staged one is scanned all the same.
: >"$repo/overlay/hypr/bindings.lua"
: >"$repo/docs/COMMAND_AUDIT.md"
# Shell code outside plugins/ runs helpers too.
mkdir -p "$tree/usr/share/cachy-omarchy/upstream/shell/services"
echo 'command: [root.omarchyPath + "/bin/omarchy-fixture-service"]' \
  >"$tree/usr/share/cachy-omarchy/upstream/shell/services/Fixture.qml"
printf 'pkgname=cachy-omarchy-shell\ndepends=()\noptdepends=()\n' >"$repo/packages/cachy-omarchy-shell/PKGBUILD"
: >"$COO_TEST_SANDBOX/empty.tsv"
printf 'omarchy-fixture\nomarchy-fixture-missing\nomarchy-fixture-service\n' >"$COO_TEST_SANDBOX/helpers.txt"
out=$(python3 "$REPO_ROOT/tests/runtime/closure_check.py" --tree "$tree" --repo "$repo" \
  --map "$COO_TEST_SANDBOX/empty.tsv" --exceptions "$COO_TEST_SANDBOX/empty.tsv" \
  --upstream-helpers "$COO_TEST_SANDBOX/helpers.txt" 2>/dev/null)
assert_eq "$?:$out" "1:UNMAPPED_COMMAND coo-no-such-tool
UNRESOLVED_ARGV omarchy-fixture: [tool, 'x']
UNSTAGED_REACHABLE omarchy-fixture-missing
UNSTAGED_REACHABLE omarchy-fixture-service" "the verdict covers a Python helper and the whole shell tree"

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
function profile(own) {
  return [
    own ? "own-service" : "no-own-service",
    "bar"
  ].join("|")
}
QML
)" "omarchy-ctl" "later blocks, variable-headed argv and joined strings are not commands"

[[ $ASSERT_FAILURES -eq 0 ]]
