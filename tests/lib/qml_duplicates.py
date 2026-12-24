#!/usr/bin/env python3
"""Report object members bound twice in one QML object.

QML rejects the whole file for this ("Property value set multiple times"), and
every type that uses it becomes unavailable. A patch that adds a handler
upstream has since added too still applies cleanly, so only the result shows it.
This is a text scan (no Qt needed): strings and comments are blanked, then the
members of each `Type { ... }` block are counted.
"""
import re
import sys
from pathlib import Path

NOISE_RE = re.compile(
    r"//[^\n]*|/\*.*?\*/|\"(?:[^\"\\\n]|\\.)*\"|'(?:[^'\\\n]|\\.)*'|`(?:[^`\\]|\\.)*`", re.S
)
# `Type {`, `Ns.Type {`, `Behavior on x {`: a QML object, not a JS block.
OBJECT_RE = re.compile(r"(?:^|[\s:\[,;])(?:[A-Za-z_]\w*\.)*[A-Z]\w*(?:\s+on\s+[\w.]+)?\s*$")
MEMBER_RE = re.compile(r"(?:^|[;{\n])[ \t]*([A-Za-z_][\w.]*)[ \t]*:")


def blank(match):
    return "".join(c if c == "\n" else " " for c in match.group(0))


def duplicates(text):
    text = NOISE_RE.sub(blank, text)
    # Each frame: [is_object, own text]. Nested blocks are left out of it.
    stack, found = [[False, ""]], []
    for i, c in enumerate(text):
        if c in "{[(":
            is_object = c == "{" and bool(OBJECT_RE.search(text[max(0, i - 200):i]))
            stack[-1][1] += "\0"
            stack.append([is_object, "\n"])
        elif c in "}])" and len(stack) > 1:
            is_object, own = stack.pop()
            if is_object:
                names = MEMBER_RE.findall(own)
                line = text.count("\n", 0, i) + 1
                found += [(line, n) for n in sorted(set(names)) if names.count(n) > 1]
        else:
            stack[-1][1] += c
    return found


if __name__ == "__main__":
    bad = 0
    for path in sorted(Path(sys.argv[1]).rglob("*.qml")):
        for line, name in duplicates(path.read_text(errors="replace")):
            print(f"{path}: {name} is bound more than once in the object ending at line {line}")
            bad = 1
    sys.exit(bad)
