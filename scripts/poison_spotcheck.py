#!/usr/bin/env python3
"""Fresh poison recheck of a random sample of the final passing answers whose rows were taken over from main (those
rows carry no hash of the code they were made with), compared with the cached rows.
usage: python3 scripts/poison_spotcheck.py --cache poison/recheck.jsonl
          --coverage poison/coverage.csv --out DIR [--n 600] [--seed 1] [--jobs 16]"""

import argparse
import collections
import concurrent.futures
import csv
import json
import os
import random

import poison_recheck as P
from desc_repair import trajectories
from gen_desc import load_records
from paths import FREEZE
from perf_run import answer_file


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--freeze", default=os.path.dirname(FREEZE))
    for a in ("--cache", "--coverage", "--out"):
        ap.add_argument(a, required=True)
    ap.add_argument("--n", type=int, default=600)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--jobs", type=int, default=16)
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    cache = {}
    for l in open(args.cache):
        r = json.loads(l)
        cache[r["key"]] = r
    covered = {(r["run"], r["cell"]) for r in csv.DictReader(open(args.coverage)) if r["covered_on_main"] == "1"}
    finals = []
    for run in sorted({r for r, _ in covered}):
        for cell, rounds in trajectories(load_records(os.path.join(args.freeze, "results", run))).items():
            if (run, cell) in covered:
                finals.append((run, cell, rounds[-1]))
    sample = random.Random(args.seed).sample(sorted(finals, key=lambda t: t[:2]), args.n)
    inc = P.headers(args.out)

    def one(t):
        run, cell, r = t
        path = answer_file(os.path.join(args.freeze, "results", run), r)
        out = {}
        for mode in ("control", "poisoned"):
            out[mode] = P.check(path, r["kernel"], inc[mode], os.path.join(args.out, "bin", mode, run, cell))["stage"]
        return t, out

    diffs, n = [], 0
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
        for (run, cell, _), out in pool.map(one, sample):
            n += 1
            for mode, stage in out.items():
                if cache[f"{run} {cell} {mode}"]["stage"] != stage:
                    diffs.append((run, cell, mode, cache[f"{run} {cell} {mode}"]["stage"], stage))
    kinds = collections.Counter(r for r, _, _ in sample)
    with open(os.path.join(args.out, "spot_check.md"), "w") as f:
        f.write(f"# Fresh recheck of {n} covered answers (seed {args.seed}) against the rows taken over from main\n\n"
                f"By run: {dict(kinds)}\n\nDifferent verdicts: {len(diffs)}\n\n")
        for d in diffs:
            f.write("- " + " ".join(map(str, d)) + "\n")
    print(open(os.path.join(args.out, "spot_check.md")).read())


if __name__ == "__main__":
    main()
