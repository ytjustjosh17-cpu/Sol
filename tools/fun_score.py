#!/usr/bin/env python3
"""The measured half of Sol's fun score (docs/FUN_SCORE.md), out of 50.

    python3 tools/fun_score.py                 # seeds 1 2 3, 60 days each (1 to 3 min on 4 cores)
    python3 tools/fun_score.py --seeds 7 --days 40
    python3 tools/fun_score.py --logs DIR      # keep the robot's logs in DIR (and reuse them with --reuse)
    python3 tools/fun_score.py --verify        # also prove the probe plays exactly like pacing_sim (one seed, 10 days)
    python3 tools/fun_score.py --json          # the numbers as JSON

It runs game/tests/fun_probe.gd: the pacing robot (SIM_REBIRTH=rate,
SIM_VIDEOS=1: a player who rebirths at the Good time and makes videos), which
only reads the game and prints one line per visit. Nothing here changes the
game. Each metric is scored 0 to 10 against a band (BANDS), then weighted
(WEIGHTS add up to 50). The player panel is the other 50 (FUN_SCORE.md).
"""
import argparse
import json
import os
import statistics as st
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GAME = ROOT / "game"

# metric: (bad, good). Linear between them, clipped to 0..10. A band given as
# (bad_low, good_low, good_high, bad_high) scores 10 inside the good range.
BANDS = {
    "cadence": (0.20, 0.80),     # share of visits that bring a first-ever thing (avg of 4 phases)
    "dead": (0.40, 0.05),        # share of visits with no beat and no real step
    "choice": (0.10, 0.50),      # share of visits with 2+ buys within 20% of the best payback
    "variety": (1.0, 3.0),       # effective number of income sources and of time sinks (avg)
    "rebirth": (0.15, 0.40, 0.75, 1.0),  # run 2 and 3 time to run 1's peak / run 1's time
    "hook": (0.0, 1.0),          # avg of: overnight pay vs the cap, daily systems used
    "upkeep": (0.0, 2.0, 6.0, 12.0),     # upkeep actions per visit
    "runway": (14.0, 42.0),      # the last day a week still brings RUNWAY_MIN first-ever things
}
WEIGHTS = {"cadence": 8, "dead": 6, "choice": 7, "variety": 6, "rebirth": 7, "hook": 6, "upkeep": 4, "runway": 6}
RUNWAY_MIN = 28   # a week has 28 visits: under one first-ever thing a visit means the stream has dried up
NAMES = {
    "cadence": "Reward cadence", "dead": "Dead visits", "choice": "Choice depth", "variety": "Variety",
    "rebirth": "Rebirth curve", "hook": "Return hook", "upkeep": "Upkeep load", "runway": "Content runway",
}


def find_godot() -> str:
    for c in [os.environ.get("G", ""), str(Path.home() / ".cache/sol-godot/Godot_v4.4.1-stable_linux.x86_64"),
              "/godot/Godot_v4.4.1-stable_linux.x86_64"]:
        if c and os.access(c, os.X_OK):
            return c
    sys.exit("Godot 4.4.1 not found: run tools/check_all.sh --quick once (it fetches it), or set G=...")


def run_robot(g: str, script: str, seed: int, days: int, out: Path, plain: bool = False) -> Path:
    env = dict(os.environ, SIM_REBIRTH="never" if plain else "rate", SIM_VIDEOS="0" if plain else "1", SIM_SEED=str(seed))
    with open(out, "w") as f:
        subprocess.run([g, "--headless", "--path", str(GAME), "-s", script, "--", str(days)],
                       env=env, stdout=f, stderr=subprocess.STDOUT, timeout=3600, check=False)
    return out


def band(name: str, x: float) -> float:
    b = BANDS[name]
    if len(b) == 4:
        lo_bad, lo_good, hi_good, hi_bad = b
        if x < lo_good:
            return max(0.0, min(10.0, 10.0 * (x - lo_bad) / (lo_good - lo_bad)))
        if x > hi_good:
            return max(0.0, min(10.0, 10.0 * (hi_bad - x) / (hi_bad - hi_good)))
        return 10.0
    bad, good = b
    return max(0.0, min(10.0, 10.0 * (x - bad) / (good - bad)))


def parse(path: Path) -> dict:
    visits, end, marks, rebirths = [], None, {}, []
    for line in path.read_text(errors="replace").splitlines():
        if line.startswith("FUN "):
            visits.append(json.loads(line[4:]))
        elif line.startswith("FUNEND "):
            end = json.loads(line[7:])
        elif line.startswith("Videos: ") and " recorded (" in line:
            n = int(line.split()[1])
            q = int(line.split(" recorded (")[1].split()[0])
            marks["_videos_full"] = float(n - q)
        elif "REBIRTH " in line and "run took" in line:
            rebirths.append(float(line.split("on day")[1].split("(")[0]))
        elif line.startswith("  ") and " day " in line and "Net worth $1e" in line:
            label, day = line.rsplit(" day ", 1)
            marks[label.strip()] = float(day)
    if end is None or not visits:
        sys.exit(f"{path}: the robot did not finish (no FUNEND line); see the log")
    return {"visits": visits, "end": end, "marks": marks, "rebirths": rebirths}


def share(vs, pred) -> float:
    return sum(1 for v in vs if pred(v)) / max(1, len(vs))


def measure(r: dict) -> dict:
    V, E, M, R = r["visits"], r["end"], r["marks"], r["rebirths"]
    days = max(v["day"] for v in V)
    out = {}
    # 1. Reward cadence: share of visits with a first-ever thing, by phase
    # (day 1, days 2-7, days 8-21, runs 3 and later), averaged.
    phases = {"day 1": [v for v in V if v["day"] < 1], "week 1": [v for v in V if 1 <= v["day"] < 7],
              "weeks 2-3": [v for v in V if 7 <= v["day"] < 21], "run 3+": [v for v in V if v["run"] >= 3]}
    ph = {k: share(vs, lambda v: v["first"] > 0) for k, vs in phases.items() if vs}
    out["cadence"] = (st.mean(ph.values()), ph)
    # 2. Dead visits: no beat (goal, unlock, expansion, rival, first-ever
    # thing) and no real step (pacing_sim's _steps) in the visit.
    dead = share(V, lambda v: v["beats"] == 0 and v["steps"] == 0)
    late = [v for v in V if v["day"] >= 40]
    out["dead"] = (dead, {"after day 40": share(late, lambda v: v["beats"] == 0 and v["steps"] == 0) if late else None})
    # 3. Choice depth: visits whose best buys hold 2+ distinct options within 20%.
    out["choice"] = (share(V, lambda v: v["near"] >= 2), {"mean options near the best": round(st.mean(v["near"] for v in V), 2)})
    # Beside it, never in the total: visits where Next shows two directions
    # ("Faster now" and "Bigger later"), as the visit starts and as it ends.
    if all("two" in v and "two_end" in v for v in V):
        out["choice"][1]["two directions, not scored"] = {"visit starts": round(share(V, lambda v: v["two"]), 2), "visit ends": round(share(V, lambda v: v["two_end"]), 2)}
    # 4. Variety: inverse Simpson index of income by source, and of play time
    # (tycoon visit, Landfall matches, video recordings).
    src = E["src"]
    tot = sum(src.values()) or 1.0
    inc_eff = 1.0 / sum((x / tot) ** 2 for x in src.values() if x > 0)
    lf_s = float(E["lf"].get("secs", 0.0))
    vid_s = 30.0 * float(M.get("_videos_full", 0.0))   # a full recording is a 30 s round (pacing_sim VID_ROUND_S)
    play_s = E["play_h"] * 3600.0
    t = [max(0.0, play_s - lf_s - vid_s), lf_s, vid_s]
    time_eff = 1.0 / sum((x / sum(t)) ** 2 for x in t if x > 0)
    out["variety"] = ((inc_eff + time_eff) / 2.0, {"income sources": round(inc_eff, 2), "time sinks": round(time_eff, 2),
                      "income %": {k: round(100 * v / tot, 1) for k, v in src.items()}})
    # 5. Rebirth curve: how long run 2 and run 3 take to reach run 1's peak
    # net worth mark, against run 1. Plus how alike the late runs are.
    ratios = {}
    if R:
        peak = max((k for k in M if not k.startswith(("run ", "_"))), key=lambda k: M[k], default=None)
        r1 = M.get(peak, R[0]) if peak else R[0]
        for n in (2, 3):
            key = f"run {n}: {peak}"
            if key in M and len(R) >= n - 1:
                ratios[f"run {n}"] = round((M[key] - R[n - 2]) / max(r1, 1e-9), 2)
    lens = [b - a for a, b in zip([0.0] + R, R)]
    late_runs = lens[3:]
    same = share(late_runs, lambda x: x <= min(late_runs) * 1.15) if late_runs else 0.0
    rb = st.mean(band("rebirth", x) for x in ratios.values()) if ratios else 0.0
    out["rebirth"] = (st.mean(ratios.values()) if ratios else float("nan"),
                      {"ratios": ratios, "run lengths (days)": [round(x, 1) for x in lens], "late runs alike": round(same, 2)})
    out["rebirth_score"] = rb * (1.0 - 0.5 * max(0.0, same - 0.3) / 0.7)   # half off for a loop of identical late runs
    # 6. Return hook: the first visit of each day finds overnight pay (in hours
    # of income, against the 8 h cap), and how many daily systems a day uses.
    morning = [v for v in V if v["away_h"] >= 6 and v["inc_h"] > 0]
    away = st.median(min(1.0, v["away_earned"] / v["inc_h"] / 8.0) for v in morning) if morning else 0.0
    per_day = {}
    for v in V:
        per_day.setdefault(int(v["day"]), set()).update(k for k in v["kinds"] if k in ("goal_daily", "goal_weekly", "goal_monthly", "unlock", "rival", "secret"))
    hab = {k: int(x) for k, x in E["habits"].items() if int(x) > 0}
    daily_sys = st.mean(len(s) for s in per_day.values()) + min(4, len([k for k in hab if k in ("wheel", "restock", "convert", "pc")])) \
        + (1 if int(E["lf"].get("matches", 0)) > 0 else 0)
    out["hook"] = ((away + min(1.0, daily_sys / 5.0)) / 2.0, {"overnight pay / 8 h cap (median)": round(away, 2),
                   "daily systems used": round(daily_sys, 1)})
    # 7. Upkeep load: claims and chores per visit (habits, suns, goals, deals).
    out["upkeep"] = (st.mean(v["chores"] for v in V), {})
    # 8. Content runway: the last day a week still brings RUNWAY_MIN or more
    # first-ever things (the run's length if the last week still does). The
    # longest week-plus stretch with fewer (a drought) is reported too.
    fd = sorted(E["first_days"])
    runway, d, drought, dry_from = 0.0, 0.0, 0.0, None
    while d + 7.0 <= days + 1e-9:
        n = sum(1 for x in fd if d <= x < d + 7.0)
        if n >= RUNWAY_MIN:
            runway = min(days, d + 7.0)
            dry_from = None
        else:
            dry_from = d if dry_from is None else dry_from
            drought = max(drought, d + 7.0 - dry_from)
        d += 0.5
    out["runway"] = (runway, {"first-ever things": E["first_keys"], "last one on day": round(E["last_first_day"], 1),
                     "per week": [sum(1 for x in fd if w * 7 <= x < w * 7 + 7) for w in range(int(days // 7) + 1)],
                     "longest drought (days)": round(drought, 1), "capped by run length": runway >= days})
    return out


def score(runs: list) -> dict:
    res = {}
    for k in WEIGHTS:
        vals = [m[k][0] for m in runs]
        if k == "rebirth":
            s = st.mean(m["rebirth_score"] for m in runs)
        else:
            s = st.mean(band(k, x) for x in vals)
        res[k] = {"value": round(st.mean(vals), 3), "score": round(s, 1), "points": round(s / 10.0 * WEIGHTS[k], 1),
                  "weight": WEIGHTS[k], "detail": runs[0][k][1], "seeds": [round(x, 3) for x in vals]}
    res["total"] = round(sum(r["points"] for r in res.values()), 1)
    return res


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--seeds", type=int, nargs="+", default=[1, 2, 3])
    ap.add_argument("--days", type=int, default=60)
    ap.add_argument("--logs", default="")
    ap.add_argument("--reuse", action="store_true", help="read the logs in --logs instead of running the robot")
    ap.add_argument("--verify", action="store_true")
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()
    logs = Path(a.logs) if a.logs else Path(tempfile.mkdtemp(prefix="sol-fun-"))
    logs.mkdir(parents=True, exist_ok=True)
    paths = [logs / f"fun_s{s}.log" for s in a.seeds]
    if not a.reuse:
        g = find_godot()
        with ThreadPoolExecutor(max_workers=max(1, min(len(a.seeds), os.cpu_count() or 1))) as ex:
            list(ex.map(lambda sp: run_robot(g, "res://tests/fun_probe.gd", sp[0], a.days, sp[1]), zip(a.seeds, paths)))
    if a.verify:
        # No rebirths and no videos, plain run before and after the probe. The
        # robot is not always repeatable: Game.loan_spend_gain() keeps its
        # answer for one wall-clock second, so a busy machine can tip a loan
        # choice. If the two plain runs differ too, the check can't decide.
        g = find_godot()
        plain = [x for x in [run_robot(g, "res://tests/pacing_sim.gd", a.seeds[0], 10, logs / "verify_plain1.log", True)]]
        p1 = run_robot(g, "res://tests/fun_probe.gd", a.seeds[0], 10, logs / "verify_probe.log", True)
        plain.append(run_robot(g, "res://tests/pacing_sim.gd", a.seeds[0], 10, logs / "verify_plain2.log", True))
        probe = [x for x in p1.read_text().splitlines() if not x.startswith("FUN")]
        outs = [x.read_text().splitlines() for x in plain]
        what = "the probe plays exactly like pacing_sim (seed %d, 10 days, no rebirths or videos)" % a.seeds[0]
        if probe in outs:
            print("PASS  " + what)
        elif outs[0] != outs[1]:
            print("SKIP  " + what + ": two plain runs differed too (machine busy?); run --verify again")
        else:
            print("FAIL  " + what)
            sys.exit(1)
    runs = [measure(parse(p)) for p in paths]
    res = score(runs)
    if a.json:
        print(json.dumps(res, indent=1))
        return
    print(f"Sol fun score, measured half (seeds {' '.join(map(str, a.seeds))}, {a.days} days; logs in {logs})")
    print(f"{'Metric':16} {'value':>8} {'score':>6} {'points':>7}")
    for k in WEIGHTS:
        r = res[k]
        print(f"{NAMES[k]:16} {r['value']:8.2f} {r['score']:6.1f} {r['points']:5.1f}/{r['weight']}")
        print(f"    {json.dumps(r['detail'])}")
    print(f"MEASURED {res['total']:.1f} / 50")


if __name__ == "__main__":
    main()
