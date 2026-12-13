#!/usr/bin/env python3
"""Summarize test coverage of the engine (Sources/ParleyCore).

Reads the JSON that `swift test --enable-code-coverage` writes, prints a table,
and optionally writes a shields.io endpoint file for the README badge.

    ./scripts/test.sh --enable-code-coverage
    python3 scripts/coverage.py "$(swift test --show-codecov-path)" [coverage.json]

The app target (Sources/Parley) has no tests, so it is not part of the number.
"""
import json
import sys


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    with open(sys.argv[1]) as handle:
        files = json.load(handle)["data"][0]["files"]

    rows, total, covered = [], 0, 0
    for item in files:
        name = item["filename"]
        marker = "/Sources/ParleyCore/"
        if marker not in name:
            continue
        lines = item["summary"]["lines"]
        total += lines["count"]
        covered += lines["covered"]
        rows.append((name.split(marker)[1], lines["covered"], lines["count"]))
    if total == 0:
        print("No coverage data for Sources/ParleyCore")
        return 1

    percent = 100 * covered / total
    print("### Engine test coverage\n")
    print("| File | Lines covered | Percent |")
    print("|---|---:|---:|")
    for name, hit, count in sorted(rows):
        share = 100 * hit / count if count else 100
        print(f"| `{name}` | {hit}/{count} | {share:.1f}% |")
    print(f"| **Total** | **{covered}/{total}** | **{percent:.1f}%** |")

    if len(sys.argv) > 2:
        color = "brightgreen" if percent >= 80 else "green" if percent >= 70 else "yellow" if percent >= 50 else "red"
        badge = {"schemaVersion": 1, "label": "engine coverage", "message": f"{percent:.0f}%", "color": color}
        with open(sys.argv[2], "w") as handle:
            json.dump(badge, handle)
    return 0


if __name__ == "__main__":
    sys.exit(main())
