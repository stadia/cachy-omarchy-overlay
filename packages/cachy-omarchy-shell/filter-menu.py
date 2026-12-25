#!/usr/bin/env python3
"""업스트림 메뉴에서 눌러도 동작할 수 없는 행을 뺀다.

usage: filter-menu.py <menu.jsonc> <upstream bin> <staged bin>

업스트림 bin/ 에 있는 omarchy-* 를 action 에서 부르는데 우리가 싣지 않았으면 그
행을 뺀다. 자식이 모두 빠진 하위 메뉴는 셸(MenuModel.isVisible)이 숨긴다.
"""
import json
import os
import re
import sys

# cachy-omarchy-overlay 가 /usr/bin 에 싣는 적응 카피 (overlay/compat/bin).
COMPAT = {
    "omarchy-restart-shell",
    "omarchy-theme-set-browser",
    "omarchy-theme-set-keyboard",
    "omarchy-update-available",
}
# 헬퍼는 실었지만 외부 앱이 있어야 동작하는 행.
NEEDS_COMMAND = {
    "trigger.share.clipboard": "localsend",
    "trigger.share.file": "localsend",
    "trigger.share.folder": "localsend",
}
ROW = re.compile(r'^\s*"([^"]+)"\s*:\s*(\{.*\})\s*,?\s*$')
ROW_START = re.compile(r'^\s*"[^"]+"\s*:\s*\{')


def main():
    menu, upstream_bin, staged_bin = sys.argv[1:]
    missing = set(os.listdir(upstream_bin)) - set(os.listdir(staged_bin)) - COMPAT
    kept, dropped, guarded = [], 0, set()
    with open(menu, encoding="utf-8") as handle:
        for line in handle.read().split("\n"):
            match = ROW.match(line)
            if not match:
                if ROW_START.match(line):
                    sys.exit(f"filter-menu: a row spans several lines: {line.strip()}")
                kept.append(line)
                continue
            key, row = match.group(1), json.loads(match.group(2))
            if missing & set(re.findall(r"omarchy-[a-z0-9-]+", row.get("action", ""))):
                dropped += 1
                continue
            if key in NEEDS_COMMAND:
                if "when" in row:
                    sys.exit(f"filter-menu: {key} now has its own guard")
                guard = json.dumps(f"omarchy-cmd-present {NEEDS_COMMAND[key]}")
                line = line.replace('"action"', f'"when":{guard},"action"', 1)
                guarded.add(key)
            kept.append(line)
    if guarded != set(NEEDS_COMMAND):
        sys.exit(f"filter-menu: rows not found: {sorted(set(NEEDS_COMMAND) - guarded)}")
    with open(menu, "w", encoding="utf-8") as handle:
        handle.write("\n".join(kept))
    print(f"filter-menu: removed {dropped} rows")


if __name__ == "__main__":
    main()
