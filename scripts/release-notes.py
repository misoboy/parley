#!/usr/bin/env python3
"""CHANGELOG.md 에서 한 버전의 항목을 뽑아 릴리스 노트로 출력한다.

사용: python3 scripts/release-notes.py 0.2.0
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPO = "https://github.com/misoboy/parley"


def section(changelog: str, version: str) -> str:
    """`## [version]` 제목 아래부터 다음 `## [` 제목 앞까지."""
    lines = changelog.splitlines()
    start = next((i for i, line in enumerate(lines) if line.startswith(f"## [{version}]")), None)
    if start is None:
        raise SystemExit(f"CHANGELOG.md has no section for {version}")
    body = []
    for line in lines[start + 1:]:
        if line.startswith("## [") or re.match(r"^\[[^\]]+\]: ", line):
            break
        body.append(line)
    return "\n".join(body).strip()


def notes(version: str) -> str:
    changes = section((ROOT / "CHANGELOG.md").read_text(encoding="utf-8"), version)
    dmg = f"Parley-{version}.dmg"
    return f"""## Download

Get **{dmg}** below, open it and drag Parley into Applications. It runs on macOS 14 or later, on Apple silicon and Intel.

Parley is not signed with a paid Apple developer certificate, so macOS blocks it the first time. Open it once, then go to System Settings, Privacy & Security, and click **Open Anyway**. Or run `xattr -dr com.apple.quarantine /Applications/Parley.app` in Terminal. Details: [first open]({REPO}#first-open).

To check the download: `shasum -a 256 -c {dmg}.sha256`

## Changes

{changes}

## Before you use Edit or Run

Parley starts agent CLIs on your machine and can let one of them change files and run commands. Please read the [Safety section]({REPO}#safety) first.
"""


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    print(notes(sys.argv[1].lstrip("v")))
