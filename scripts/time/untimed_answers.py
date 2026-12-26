#!/usr/bin/env python3
# Passing answers that the main timings never collected, rebuilt for perf_run.py.
# A cell's final answer is its attempt that finished last by the `time` field of its records (trajectories() in
# desc_repair.py takes the last complete attempt in file order, which misses a pass when an older attempt that ended
# without an answer is appended after it, and perf_run.py collects at its start, before late answers arrive).
# usage: python3 scripts/time/untimed_answers.py --out DIR [--list-all]
#   --out DIR    writes DIR/runs/<run>/calls/answers.jsonl (the records of each answer's final attempt) and
#                DIR/runs/<run>/code/<cell>.r<round>.S (the program from data/answers/<run>/, checked against the asm_sha of
#                the record), the input of
#                perf_run.py DIR/runs/<run> --out ...
#   --list-all   also list every cell of the frozen runs whose final attempt by time differs from the one that
#                trajectories() takes, and every passing cell of the frozen runs that the main timings do not hold
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import collections
import json
import os
import sys

from desc_repair import trajectories  # noqa: E402
from gen_desc import load_records, sha  # noqa: E402
from paths import FREEZE, REPO, TIMING_SETS, code_file  # noqa: E402

PERF = {"desc_full": "textbook", "desc_thinking": "textbook", "desc_viac": "textbook", "desc_claude": "textbook",
        "desc_spark": "application", "desc_lib": "library"}
CELLS = [("desc_thinking", "sort8", "L0", "zai-org/GLM-5.3-Flash@reasoning-none", 0),
         ("desc_thinking", "trmm", "L0", "zai-org/GLM-5.3-Flash@reasoning-none", 4),
         ("desc_thinking", "trmm", "L1", "zai-org/GLM-5.3-Flash@reasoning-none", 4),
         ("desc_thinking", "trmm", "L3", "zai-org/GLM-5.3-Flash@reasoning-none", 4),
         ("desc_spark", "spark_rkupdate", "L0", "moonshotai/Kimi-K3", 1),
         ("desc_spark", "spark_rkupdate", "L1", "moonshotai/Kimi-K3", 1),
         ("desc_spark", "spark_rkupdate", "L0", "moonshotai/Kimi-K3", 2),
         ("desc_spark", "spark_rkupdate", "L2", "moonshotai/Kimi-K3", 2),
         ("desc_spark", "spark_rkupdate", "L1", "moonshotai/Kimi-K3", 4)]


def attempts(records):
    cells = collections.defaultdict(list)
    for r in records:
        if r["round"] == 0:
            cells[r["cell"]].append([])
        if cells[r["cell"]]:
            cells[r["cell"]][-1].append(r)
    return cells


def final_by_time(tries):
    return max(tries, key=lambda t: t[-1]["time"])


def cell_name(kernel, level, model, repeat):
    return f"{kernel}__{level}__{model.replace('/', '_')}__rep{repeat}"


def list_all():
    for run in sorted(PERF):
        records = load_records(os.path.join(FREEZE, run))
        file_order = trajectories(records)
        main_cells = {p["cell"] for p in map(json.loads, open(os.path.join(TIMING_SETS[PERF[run]], "programs.jsonl")))
                      if p["run"] == run}
        diff, untimed = [], []
        for cell, tries in attempts(records).items():
            last = final_by_time(tries)[-1]
            chosen = file_order.get(cell, [None])[-1]
            if chosen is None or chosen["time"] != last["time"]:
                diff.append((cell, last["stage"], chosen["stage"] if chosen else None))
            if last["stage"] == "pass" and cell not in main_cells:
                untimed.append(cell)
        print(f"{run}: {len(diff)} cells whose final attempt by time is not the one trajectories() takes "
              f"({sum(1 for d in diff if d[1] == 'pass')} of them pass by time), "
              f"{len(untimed)} passing cells (by time) without a program in the main timings")
        for d in diff:
            if d[1] == "pass":
                print("   passes by time, trajectories() takes", d[2], d[0])
        for c in untimed:
            print("   untimed:", c)


def make(out):
    for run in sorted({c[0] for c in CELLS}):
        calls = os.path.join(out, "runs", run, "calls")
        code = os.path.join(out, "runs", run, "code")
        os.makedirs(calls, exist_ok=True)
        os.makedirs(code, exist_ok=True)
        tries_of = attempts(load_records(os.path.join(FREEZE, run)))
        rows = []
        for r, kernel, level, model, repeat in CELLS:
            if r != run:
                continue
            cell = cell_name(kernel, level, model, repeat)
            final = final_by_time(tries_of[cell])
            last = final[-1]
            assert last["stage"] == "pass", (cell, last["stage"])
            src = code_file(run, cell, last["round"], last["asm_sha"])
            asm = open(src).read()
            assert sha(asm.rstrip()) == last["asm_sha"] or sha(asm) == last["asm_sha"], (cell, "code differs from the record")
            with open(os.path.join(code, f"{cell}.r{last['round']}.S"), "w") as f:
                f.write(asm.rstrip() + "\n")
            rows += final
            print(f"{run} {cell} round {last['round']} ({len(tries_of[cell])} attempts, final by time "
                  f"{last['time']}): asm_sha {last['asm_sha']} matches; from {os.path.relpath(src, REPO)}")
        with open(os.path.join(calls, "answers.jsonl"), "w") as f:
            for row in rows:
                f.write(json.dumps(row) + "\n")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--out", required=True)
    p.add_argument("--list-all", action="store_true")
    a = p.parse_args()
    if a.list_all:
        list_all()
    make(a.out)


if __name__ == "__main__":
    main()
