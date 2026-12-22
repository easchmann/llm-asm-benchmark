#!/usr/bin/env python3
# histogram re-time against the main timings: the histogram cells of tab:perkernel (speed over gcc -O3, geomean over
# the passing cells) from each perf directory, and the per-program ratio of median times between the two sessions
# usage: python3 scripts/histogram_retime.py RETIME_DIR [--perf results/perf] > report.md
import argparse
import os
import statistics
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from desc_perf import Data, cells_of, geomean  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FREEZE = os.path.join(os.environ.get("FREEZE_DIR", os.path.join(REPO, "freeze")), "results")
MODELS = [("desc_claude", "claude-opus-5@thinking-on", "Claude Opus 5"),
          ("desc_claude", "claude-opus-5-5@thinking-on", "Claude Opus 5.5"),
          ("desc_full", "moonshotai/Kimi-K3", "Kimi-K3"),
          ("desc_claude", "claude-sonnet-5-5@thinking-on", "Claude Sonnet 5.5")]
PAPER_SMALL = {"Claude Opus 5": 1.28, "Claude Opus 5.5": 1.30, "Kimi-K3": 1.06, "Claude Sonnet 5.5": 0.84}
SIZES = ["small", "large"]
K = "histogram"


def cells_table(data):
    cells = cells_of([os.path.join(FREEZE, r) for r in ("desc_claude", "desc_full")], data)
    out = {}
    for s in SIZES:
        o3 = data.ref(K, s) / data.base[K, "gcc-O3-native", s]
        out["gcc -O3 / -O2", s] = (o3, None)
        for run, model, name in MODELS:
            xs = [c[s] for c in cells if (c["run"], c["model"], c["kernel"]) == (run, model, K) and c["passed"] and c[s]]
            out[name, s] = (geomean(xs) / o3, len(xs))
    return out


def main():
    p = argparse.ArgumentParser()
    p.add_argument("retime")
    p.add_argument("--perf", default=os.path.join(REPO, "results", "perf"))
    a = p.parse_args()
    new, main_ = Data(a.retime, "med"), Data(a.perf, "med")
    tn, tm = cells_table(new), cells_table(main_)
    print("# histogram re-time against the main timings\n")
    print("Speed over gcc -O3 (geomean over the passing cells; median times):\n")
    print("| column | paper | main timings | re-time | cells |\n|---|---|---|---|---|")
    for s in SIZES:
        for name in ["gcc -O3 / -O2"] + [m[2] for m in MODELS]:
            paper = PAPER_SMALL.get(name) if s == "small" else None
            n = tn[name, s][1]
            print(f"| {name} {s} | {'' if paper is None else f'{paper:.2f}'} | {tm[name, s][0]:.3f} | "
                  f"{tn[name, s][0]:.3f} | {'' if n is None else n} |")
    print("\ngcc -O2 reference, small: main timings {:.0f} ns, re-time {:.0f} ns.\n".format(main_.ref(K, "small"),
                                                                                         new.ref(K, "small")))
    print("Per program, median time re-time / main timings (programs ok in both):\n")
    print("| size | programs | median | 5th pct | 95th pct | outside +-5% | > 1.5x or < 0.67x |\n|---|---|---|---|---|---|---|")
    for s in SIZES:
        r = sorted(row["med_ns"] / main_.job[h, k, z]["med_ns"] for (h, k, z), row in new.job.items()
                   if k == K and z == s and row["status"] == "ok" and (h, k, z) in main_.job
                   and main_.job[h, k, z]["status"] == "ok")
        n = len(r)
        print(f"| {s} | {n} | {statistics.median(r):.3f} | {r[n // 20]:.3f} | {r[-(n // 20)]:.3f} | "
              f"{sum(abs(x - 1) > 0.05 for x in r)} | {sum(x > 1.5 or x < 1 / 1.5 for x in r)} |")


if __name__ == "__main__":
    main()
