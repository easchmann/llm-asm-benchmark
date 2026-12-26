#!/usr/bin/env python3
# Passing programs that hit the 120 s limit of perf_run.py in the main timings: run each once without the limit, at the
# size where it timed out, in the harness's result-check mode (reference call, one call of the program, comparison), and
# record the wall time of the process. One row per program in DIR/unlimited.jsonl; resumable.
# Order: textbook programs first, then the library programs (fft) from the shortest to the longest expected time; the
# expected time is the median time of the program at the small size in the main timings.
# usage (under the timing lock):
#   flock $LOCK python3 scripts/time/perf_unlimited.py --out DIR [--hours 48] [--core 20]
#   python3 scripts/time/perf_unlimited.py --out DIR --list      print the programs and the order, run nothing
# No new program is started once the programs run so far have used --hours of wall time.
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import collections
import json
import os
import sys
import time

import perf_run  # noqa: E402
from paths import program_file  # noqa: E402
from perf_session import SETS, Session  # noqa: E402


def timed_out():
    """[(set, hash, kernel, size, expected_ns, cells)] for every passing program that timed out in the main runs"""
    from desc_perf import Data
    rows = []
    for name, perf in SETS:
        d = Data(perf, "med")
        cells = collections.defaultdict(list)
        files = {}
        for p in d.programs:
            if p["run"] != "baseline" and p.get("hash"):
                cells[p["hash"], p["kernel"]].append({"run": p["run"], "cell": p["cell"], "level": p["level"],
                                                      "model": p["model"], "repeat": p["repeat"]})
                files.setdefault((p["hash"], p["kernel"]), program_file(p))
        for (h, k, s), r in d.job.items():
            if r["status"] == "timeout":
                small = d.job.get((h, k, "small"))
                rows.append({"set": name, "hash": h, "kernel": k, "size": s, "main_wall_s": r["wall_s"],
                             "small_ns": small["med_ns"] if small and small["status"] == "ok" else None,
                             "cells": cells[h, k], "file": files.get((h, k))})
    rows.sort(key=lambda r: (r["set"] != "textbook", r["small_ns"] if r["small_ns"] is not None else float("inf"),
                             r["kernel"], r["hash"]))
    return rows


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--out", required=True)
    p.add_argument("--core", type=int, default=20)
    p.add_argument("--hours", type=float, default=48)
    p.add_argument("--list", action="store_true")
    a = p.parse_args()
    plan = timed_out()
    # a timing row whose program has no passing cell in programs.jsonl is not a passing program of the main runs
    orphans = [r for r in plan if not r["cells"]]
    plan = [r for r in plan if r["cells"]]
    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, "plan.json"), "w") as f:
        json.dump({"plan": plan, "timing rows without a passing cell": orphans}, f, indent=1)
    for r in orphans:
        print(f"not planned: {r['set']} {r['kernel']} {r['size']} {r['hash'][:8]}: timed out in the main runs, "
              f"but no passing cell of programs.jsonl has this machine code")
    by = collections.Counter((r["set"], r["kernel"], r["size"]) for r in plan)
    print(f"{len(plan)} programs timed out in the main runs: {dict(by)}")
    if a.list:
        for i, r in enumerate(plan, 1):
            levels = collections.Counter(c["level"] for c in r["cells"])
            print(f"{i:3d} {r['set']:9s} {r['kernel']:12s} {r['size']} {r['hash'][:8]} small "
                  f"{(r['small_ns'] or 0) / 1e6:9.3f} ms  cells {len(r['cells'])} {dict(sorted(levels.items()))}")
        return

    perf_run.TIMEOUT = int(1e6)          # no limit: neither the wall-clock timeout nor the CPU-time limit of perf_run.py
    perf_run.CPU_SECONDS = int(1e6)
    s = Session(a.out, a.core, sorted({r["kernel"] for r in plan}))
    s.log(f"session {s.id} on {s.env['host']} core {a.core}, kernel {s.env['kernel']}, {s.env['gcc']}")
    path = os.path.join(a.out, "unlimited.jsonl")
    done = {}
    if os.path.exists(path):
        for line in open(path):
            r = json.loads(line)
            done[r["hash"], r["kernel"], r["size"]] = r
    used = sum(r["wall_s"] for r in done.values())
    s.log(f"{len(done)} programs done earlier, {used / 3600:.1f} h used of {a.hours} h")
    perf_run.warm_up(s.builder, s.machine, s.log)
    s.times_reference({r["kernel"] for r in plan})
    for i, r in enumerate(plan, 1):
        key = (r["hash"], r["kernel"], r["size"])
        if key in done:
            continue
        if used >= a.hours * 3600:
            s.log(f"budget of {a.hours} h used: stopped before program {i} of {len(plan)}")
            break
        h, err = s.builder.answer(r["file"])
        if h != r["hash"]:
            s.log(f"[{i}/{len(plan)}] {r['kernel']} {r['hash'][:8]}: rebuilt object differs ({h}): skipped")
            continue
        exe, err = s.builder.exe(r["kernel"], h)
        s.log(f"[{i}/{len(plan)}] start {r['set']} {r['kernel']} {r['size']} {h[:8]} (small {(r['small_ns'] or 0) / 1e6:.3f} ms)")
        t0 = time.time()
        row = s.machine.run(exe, r["size"], check=True)
        out = {"type": "unlimited", "session": s.id, "time": time.time(), "host": s.env["host"], "core": a.core,
               "harness": perf_run.harness_id(r["kernel"]), "hash": h, "kernel": r["kernel"], "size": r["size"],
               "set": r["set"], "small_ns": r["small_ns"], "n_cells": len(r["cells"]), **row}
        with open(path, "a") as f:
            f.write(json.dumps(out) + "\n")
        done[key] = out
        used += row["wall_s"]
        s.log(f"[{i}/{len(plan)}] {row['status']} after {row['wall_s'] / 60:.1f} min"
              + (" contended" if row["contended"] else "") + f"; total {used / 3600:.1f} h")
    s.times_reference({r["kernel"] for r in plan}, "baseline_end")
    s.log("done")


if __name__ == "__main__":
    main()
