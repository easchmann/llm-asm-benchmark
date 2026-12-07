#!/usr/bin/env python3
"""Run the held-out check again on answers that failed it, to see whether any verdict changes between runs.

Input: strict_endpoint.jsonl (final round of each cell), heldout.csv, the answer code directory of answer_code.py.
Selection: every final passing cell whose held-out verdict in heldout.csv is "fail" (the NaN-guard-only cases are
included with --nan-only). Each selected answer is checked --times times with heldout_recheck.check (same build, same
sandbox, 15 s wall limit per run), --jobs at a time. Output: heldout_repeat.csv with one row per answer: the cached
verdict, the verdict of each repetition and the stage of every configuration that failed in any repetition;
changed.csv lists the answers whose verdict differs from the cached one in at least one repetition.

usage: python3 scripts/heldout_repeat.py --endpoint strict_endpoint.jsonl --heldout heldout.csv --codes DIR
          --out DIR [--times 3] [--jobs 4] [--nan-only]
"""
import argparse
import csv
import json
import os
import tempfile
import concurrent.futures

from heldout_recheck import MAIN, check, verdict


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--endpoint", required=True)
    p.add_argument("--heldout", required=True)
    p.add_argument("--codes", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--times", type=int, default=3)
    p.add_argument("--jobs", type=int, default=4)
    p.add_argument("--nan-only", action="store_true")
    a = p.parse_args()
    os.makedirs(a.out, exist_ok=True)
    final = {(r["run"], r["cell"]): r for r in map(json.loads, open(a.endpoint)) if r["final"]}
    todo = []
    for h in csv.DictReader(open(a.heldout)):
        if h["heldout"] == "fail" or (a.nan_only and h["fail_nanguard_only"] == "1"):
            r = final[h["run"], h["cell"]]
            base = os.path.join(a.codes, h["run"], "code", f"{h['cell']}.r{r['final_round']}")
            path = base + (".S" if os.path.exists(base + ".S") else ".c")
            todo.append((h, path))

    def one(t):
        h, path = t
        out = []
        for _ in range(a.times):
            with tempfile.TemporaryDirectory(prefix="heldout_rep_") as tmp:
                out.append(check(path, h["kernel"], tmp))
        return h, out

    rows = []
    with concurrent.futures.ThreadPoolExecutor(a.jobs) as pool:
        for h, reps in pool.map(one, todo):
            verdicts = [verdict(x) for x in reps]
            bad = sorted({f"{c}:{x[c]['stage']}" for x in reps for c in MAIN + ("nanguard",) if x.get(c, {}).get("stage") != "pass" and c in x})
            rows.append({"run": h["run"], "cell": h["cell"], "cached": h["heldout"], "nan_only": h["fail_nanguard_only"],
                         "verdicts": " ".join("pass" if v else "fail" if v is False else "control_fail" for v in verdicts),
                         "failing": " ".join(bad)})
            print(rows[-1]["run"], rows[-1]["cell"][:50], rows[-1]["verdicts"], flush=True)
    for name, sel in (("heldout_repeat.csv", rows),
                      ("changed.csv", [r for r in rows if any(v != r["cached"] for v in r["verdicts"].split())])):
        with open(os.path.join(a.out, name), "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=list(rows[0]))
            w.writeheader()
            w.writerows(sel)


if __name__ == "__main__":
    main()
