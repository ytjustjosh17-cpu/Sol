#!/usr/bin/env python3
"""How many checks each test run made, so a suite that stops early can't pass.

A suite once called a waiting function without `await`: it printed
"Failures: 0" and quit with its last checks never run (1.12.15).
check_all.sh now asks this script about every run's log:

  check_counts.py judge <run> <log>   prints "<count>" when fine, or
                                      "<count> <what is wrong>"
  check_counts.py record              saves the last full run's counts as the
                                      new floor (game/tests/check_counts.json)

Wrong means: no "Failures:" line at the end (the end marker), a check printed
after it, or clearly fewer checks than recorded. Counts are read from the
PASS and FAIL lines themselves, so a suite can't report a number it didn't run.
"""
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FLOOR = os.path.join(ROOT, "game", "tests", "check_counts.json")
CHECK = re.compile(r"^(PASS|FAIL|ok  )\s")
END = re.compile(r"^Failures: ")


def slack(n):
    """Checks that may go missing without a word: some depend on the hour or on luck."""
    return max(1, n // 50)


def floor():
    try:
        with open(FLOOR, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return {}


def last_file():
    d = subprocess.run(["git", "-C", ROOT, "rev-parse", "--absolute-git-dir"], capture_output=True, text=True).stdout.strip()
    return os.path.join(d, "sol-counts") if d else ""


def judge(run, text, want):
    """(count, what is wrong or "")."""
    lines = text.split("\n")
    n = sum(1 for l in lines if CHECK.match(l))
    ends = [i for i, l in enumerate(lines) if END.match(l)]
    if not ends:
        return n, "no end marker: it stopped early"
    if any(CHECK.match(l) for l in lines[ends[-1] + 1:]):
        return n, "checks ran after the end marker"
    if run not in want:
        return n, "no recorded count: run tools/check_counts.py record"
    if n < want[run] - slack(want[run]):
        return n, "only %d checks, %d recorded: some never ran" % (n, want[run])
    return n, ""


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "judge":
        with open(sys.argv[3], encoding="utf-8", errors="replace") as f:
            n, wrong = judge(sys.argv[2], f.read(), floor())
        print(("%d %s" % (n, wrong)).strip())
    elif sys.argv[1:] == ["record"]:
        got = {}
        with open(last_file(), encoding="utf-8") as f:
            for l in f:
                k, v = l.rsplit(" ", 1)
                got[k] = int(v)
        old = floor()
        for k in sorted(set(old) | set(got)):
            if old.get(k) != got.get(k):
                print("%s: %s -> %s" % (k, old.get(k, "new"), got.get(k, "gone")))
        with open(FLOOR, "w", encoding="utf-8") as f:
            json.dump(got, f, indent=1, sort_keys=True)
            f.write("\n")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
