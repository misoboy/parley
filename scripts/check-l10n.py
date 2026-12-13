#!/usr/bin/env python3
"""Check that every interface string can be shown in English.

Korean is the source language. A user-visible string is written as L("한국어")
and its English goes in Sources/ParleyCore/Localization/English+*.swift.

This script fails when it finds
  1. a Korean string literal that is not wrapped in L("..."),
  2. an L("...") key with no English entry,
  3. an L("...") key that contains Swift interpolation, which can never match
     (use L("%@ ...", value) instead).

When the same Korean needs different English in different places, write
L("일시정지", context: "button") and add "일시정지#button" to the table.

Put `// l10n:ignore` at the end of a line that must keep a bare Korean literal.

    python3 scripts/check-l10n.py                 # whole project
    python3 scripts/check-l10n.py Sources/Parley/Views/TopicBar.swift
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
TABLES = ROOT / "Sources/ParleyCore/Localization"
# 두 언어를 나란히 적는 파일과 개발용 훅은 대상이 아니다.
SKIP = {"Prompts.swift", "DebugHooks.swift"}

STRING = re.compile(r'"((?:[^"\\]|\\.)*)"')
CONTEXT = re.compile(r'\s*,\s*context:\s*"([^"]+)"')
HANGUL = re.compile(r"[가-힣]")
ENTRY = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*:\s*"')


def table_keys():
    keys = set()
    for path in TABLES.glob("English+*.swift"):
        for line in path.read_text().splitlines():
            match = ENTRY.match(line)
            if match:
                keys.add(match.group(1))
    return keys


def strip_comment(line):
    """Drop a trailing // comment that is not inside a string literal."""
    in_string = False
    index = 0
    while index < len(line) - 1:
        char = line[index]
        if char == "\\" and in_string:
            index += 2
            continue
        if char == '"':
            in_string = not in_string
        elif not in_string and line[index:index + 2] == "//":
            return line[:index]
        index += 1
    return line


def main():
    targets = [pathlib.Path(arg).resolve() for arg in sys.argv[1:]]
    if not targets:
        targets = sorted((ROOT / "Sources").rglob("*.swift"))
    keys = table_keys()
    problems = []
    for path in targets:
        if path.name in SKIP or TABLES in path.parents:
            continue
        shown = path.relative_to(ROOT)
        for number, raw in enumerate(path.read_text().splitlines(), 1):
            if raw.lstrip().startswith("//") or "l10n:ignore" in raw:
                continue
            line = strip_comment(raw)
            for match in STRING.finditer(line):
                text = match.group(1)
                if not HANGUL.search(text):
                    continue
                wrapped = line[:match.start()].rstrip().endswith("L(")
                if not wrapped:
                    problems.append(f"{shown}:{number}: not wrapped in L(): \"{text}\"")
                elif "\\(" in text:
                    problems.append(f"{shown}:{number}: interpolation inside an L() key: \"{text}\"")
                else:
                    # L("글", context: "자리") 는 표에서 "글#자리"를 먼저 찾는다.
                    context = CONTEXT.match(line, match.end())
                    wanted = f"{text}#{context.group(1)}" if context else text
                    if wanted not in keys and text not in keys:
                        problems.append(f"{shown}:{number}: no English entry: \"{wanted}\"")
    for problem in problems:
        print(problem)
    print(f"{len(problems)} problem(s), {len(keys)} English entries")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
