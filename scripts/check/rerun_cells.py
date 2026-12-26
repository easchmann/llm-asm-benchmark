#!/usr/bin/env python3
"""Cells of the frozen runs that have more than one attempt (re-asked after a gateway error, truncation or a cut-off
repair loop), and what the choice of the attempt changes. No model calls; the lost reruns are not redone.

An attempt starts at a round-0 record (as desc_repair.trajectories). An attempt is complete if its last record has a
stop_reason. For every cell with two or more attempts the table gives, per attempt, its first and last time, round-0
stage, last stage and whether it is complete, which attempt the time rule keeps (finished last) and which one file
order would keep, and whether the first answered attempt and the kept attempt differ in their round-0 result.

Summary numbers: cells with several attempts per run; cells where the first answered attempt's round 0 failed and the
kept attempt's round 0 passes ("up") and the reverse ("down"); first-try rate of each variant with the kept attempt and
with the first answered attempt ("first answer counted instead").

usage: python3 scripts/check/rerun_cells.py --out DIR
"""

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import collections
import csv
import json
import os

import manifest as M
from desc_repair import finished_at
from gen_desc import load_records
from paths import FREEZE


def attempts_of(records):
    by = collections.defaultdict(list)
    for r in records:
        if r["round"] == 0:
            by[r["cell"]].append([])
        if by[r["cell"]]:
            by[r["cell"]][-1].append(r)
    return by


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--freeze", default=os.path.dirname(FREEZE))
    p.add_argument("--out", required=True)
    args = p.parse_args()
    os.makedirs(args.out, exist_ok=True)
    rows, up, down, rates = [], collections.defaultdict(list), collections.defaultdict(list), collections.defaultdict(collections.Counter)
    per_run = collections.Counter()
    for run in M.RUNS:
        recs = load_records(os.path.join(args.freeze, "results", run))
        for cell, tries in sorted(attempts_of(recs).items()):
            complete = [t for t in tries if t[-1].get("stop_reason")]
            kept = max(complete, key=finished_at) if complete else None
            kept_file_order = complete[-1] if complete else None
            r0 = tries[0][0]
            if kept is not None:
                rates[run, r0["model"], M.kernel_set(r0["kernel"])]["cells"] += 1
                rates[run, r0["model"], M.kernel_set(r0["kernel"])]["kept_first"] += kept[0]["stage"] == "pass"
                firsts = [t for t in tries if t[0]["stage"] != "no_answer"]
                rates[run, r0["model"], M.kernel_set(r0["kernel"])]["first_answer_first"] += bool(firsts) and firsts[0][0]["stage"] == "pass"
            if len(tries) < 2:
                continue
            per_run[run] += 1
            first_answered = next((t for t in tries if t[0]["stage"] != "no_answer"), None)
            kind = "up" if (first_answered and kept and first_answered[0]["stage"] != "pass" and kept[0]["stage"] == "pass") else \
                "down" if (first_answered and kept and first_answered[0]["stage"] == "pass" and kept[0]["stage"] != "pass"
                           and kept[0]["stage"] != "no_answer") else ""
            if kind == "up":
                up[run].append(cell)
            if kind == "down":
                down[run].append(cell)
            row = {"run": run, "cell": cell, "model": r0["model"], "kernel": r0["kernel"], "n_attempts": len(tries),
                   "kept_by_time": tries.index(kept) if kept else None,
                   "kept_by_file_order": tries.index(kept_file_order) if kept_file_order else None,
                   "choice_differs": bool(kept is not kept_file_order), "round0_change": kind,
                   "kept_answered": bool(kept and kept[0]["stage"] != "no_answer"),
                   "file_order_answered": bool(kept_file_order and kept_file_order[0]["stage"] != "no_answer")}
            for i, t in enumerate(tries):
                row[f"a{i}"] = json.dumps({"first": t[0]["time"], "last": t[-1]["time"], "round0": t[0]["stage"],
                                           "last_stage": t[-1]["stage"], "rounds": len(t), "complete": bool(t[-1].get("stop_reason")),
                                           "stop": t[-1].get("stop_reason")})
            rows.append(row)
    fields = sorted({k for r in rows for k in r}, key=lambda k: (k.startswith("a") and k[1:].isdigit(), k))
    with open(os.path.join(args.out, "rerun_cells.csv"), "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(rows)
    with open(os.path.join(args.out, "rerun_summary.md"), "w") as f:
        f.write("# Cells with more than one attempt in the frozen records\n\n| run | cells with 2+ attempts | "
                "time rule and file order keep different attempts | first answer failed, kept round 0 passes (up) | "
                "first answer passed, kept round 0 fails (down) |\n|---|---|---|---|---|\n")
        for run in M.RUNS:
            f.write(f"| {run} | {per_run[run]} | {sum(r['choice_differs'] for r in rows if r['run'] == run)} | "
                    f"{len(up[run])} | {len(down[run])} |\n")
        f.write(f"\nTotal up: {sum(map(len, up.values()))}, down: {sum(map(len, down.values()))}.\n")
        f.write("\n## Cells up (first answer failed, rerun passed on its first try)\n\n")
        for run, cs in up.items():
            for c in cs:
                f.write(f"- {run} {c}\n")
        f.write("\n## Cells down\n\n")
        for run, cs in down.items():
            for c in cs:
                f.write(f"- {run} {c}\n")
        f.write("\n## First-try rate (% of requested-and-attempted cells with a complete attempt): kept attempt vs. first "
                "answered attempt\n\n| run | variant | kernel set | cells | kept | first answer | diff (points) |\n|---|---|---|---|---|---|---|\n")
        for (run, model, kset), c in sorted(rates.items()):
            if c["kept_first"] != c["first_answer_first"]:
                f.write(f"| {run} | {model} | {kset} | {c['cells']} | {100 * c['kept_first'] / c['cells']:.1f} | "
                        f"{100 * c['first_answer_first'] / c['cells']:.1f} | "
                        f"{100 * (c['first_answer_first'] - c['kept_first']) / c['cells']:+.1f} |\n")
    print(open(os.path.join(args.out, "rerun_summary.md")).read())


if __name__ == "__main__":
    main()
