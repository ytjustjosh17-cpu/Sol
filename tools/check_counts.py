#!/usr/bin/env python3
"""How many checks each test run made, so a suite that stops early can't pass.

A suite once called a waiting function without `await`: it printed
"Failures: 0" and quit with its last checks never run (1.12.15).
check_all.sh now asks this script about every run's log:

  check_counts.py judge <run> <log>   prints "<count>" when fine, or
                                      "<count> <what is wrong>"
  check_counts.py record              saves the last full run's counts as the
                                      new floor (game/tests/check_counts.json)
  check_counts.py record FILE...      the same from separate lane runs: any files
                                      holding their "COUNTS lane=..." lines
                                      (saved logs or pasted messages, "-" for stdin)

Lane runs are only taken together: every lane once, all passed, all of the same
files (tree id), every run in check_all.sh counted. Otherwise nothing is saved.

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


def wanted_runs():
    """{lane: [run keys]} as tools/check_all.sh runs them."""
    with open(os.path.join(ROOT, "tools", "check_all.sh"), encoding="utf-8") as f:
        s = f.read()
    s = s[s.find("else\n\tLANES=("):]
    s = s[:s.find("\nfi")]
    return {m[1]: [r.replace(":", "_").replace("--", "") for r in m[2].split()]
            for m in re.finditer(r'"([a-z])\|[01]\|([^"]*)"', s)}


def from_lanes(text, want):
    """(counts, problems) from the COUNTS lines of separate lane runs."""
    got, lanes, trees, bad = {}, [], set(), []
    for m in re.finditer(r"COUNTS lane=(\S+) tree=(\S*) result=(\S+) ([^\n]*)", text):
        lane, tree, res = m[1], m[2], m[3]
        if lane in lanes:
            bad.append("lane %s is there twice" % lane)
            continue
        lanes.append(lane)
        trees.add(tree)
        if res != "pass":
            bad.append("lane %s failed" % lane)
        here = {}
        for part in m[4].split():
            k, _, v = part.rpartition("=")
            if k and v.isdigit():
                here[k] = int(v)
        for k in want.get(lane, []):
            if k not in here:
                bad.append("lane %s has no count for %s" % (lane, k))
        got.update(here)
    for lane in want:
        if lane not in lanes:
            bad.append("lane %s is missing" % lane)
    if len(trees) > 1 or "" in trees:
        bad.append("the lanes tested different files (%s)" % ", ".join(sorted(trees)))
    return got, bad


def save(got):
    old = floor()
    for k in sorted(set(old) | set(got)):
        a, b = old.get(k), got.get(k)
        if a != b:
            fell = "   FEWER: some checks stopped running?" if a is not None and b is not None and b < a else ""
            print("%s: %s -> %s%s" % (k, "new" if a is None else a, "gone" if b is None else b, fell))
    with open(FLOOR, "w", encoding="utf-8") as f:
        json.dump(got, f, indent=1, sort_keys=True)
        f.write("\n")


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
        save(got)
    elif len(sys.argv) > 2 and sys.argv[1] == "record":
        text = ""
        for p in sys.argv[2:]:
            if p == "-":
                text += sys.stdin.read() + "\n"
            else:
                with open(p, encoding="utf-8", errors="replace") as f:
                    text += f.read() + "\n"
        got, bad = from_lanes(text, wanted_runs())
        if bad:
            sys.exit("Nothing saved:\n  " + "\n  ".join(bad))
        save(got)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
