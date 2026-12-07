#!/usr/bin/env python3
# Pick the programs for the counter session and tabulate the counters that the existing timings already have
# (cycles, instructions, branch misses, L1D read misses, L2 demand misses), LLM answers vs gcc/clang -O3 and OpenBLAS.
# Per (model, kernel): the best answer = highest geomean speedup over gcc-O2-v3 across both sizes (ok at both sizes),
# and the median answer (median of that geomean among the model's passing programs), from the main runs.
# OUT: output directory of the counter session
# usage: python3 -I scripts/counters_select.py --out $OUT/selection.json > $OUT/existing_counters.md
import argparse
import json
import math
import os
import statistics
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from desc_perf import COUNTERS, Data, cells_of  # noqa: E402
from md import table  # noqa: E402
from perf_run import SIZES  # noqa: E402

HOME = os.path.expanduser("~")
NM = os.path.join(HOME, "llm-asm-newmodels", "results")
RUNS = {"desc_claude": os.path.join(HOME, "llm-asm-claude", "results", "desc_claude"),
        "desc_full": os.path.join(NM, "desc_full")}
MODELS = [("desc_claude", "claude-opus-5@thinking-on", "Claude Opus 5"),
          ("desc_claude", "claude-opus-5-5@thinking-on", "Claude Opus 5.5"),
          ("desc_full", "moonshotai/Kimi-K3", "Kimi-K3"),
          ("desc_full", "moonshotai/Kimi-K3.1-Pro", "Kimi-K3.1-Pro")]
EXTRA = {"mimo": [("desc_full", "XiaomiMiMo/MiMo-V2.6-Pro-RL", "MiMo-V2.6-Pro-RL")]}   # separate session, --models mimo
KERNELS = ["2mm", "3mm", "sort8", "bicg", "dot", "gemm", "syrk", "trmm"]
BASE = ["gcc-O2-v3", "gcc-O3-native", "gcc-O3-native-fastmath", "clang-O3-native"]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--perf", default=os.path.join(NM, "perf"))
    p.add_argument("--lib", default=os.path.join(HOME, "llm-asm-lib", "results", "perf_lib"))
    p.add_argument("--out", required=True)
    p.add_argument("--models", choices=["main", *EXTRA], default="main",
                   help="main: the four models of the paper's counter table; mimo: MiMo only (later session)")
    a = p.parse_args()
    models = MODELS if a.models == "main" else EXTRA[a.models]
    data = Data(a.perf, "med")
    lib = Data(a.lib, "med")
    cells = cells_of(list(RUNS.values()), data)
    sel, rows = [], []
    for run, model, label in models:
        for k in KERNELS:
            mine = {}
            for c in cells:
                if (c["run"], c["model"], c["kernel"]) == (run, model, k) and c["small"] and c["large"]:
                    mine.setdefault(c["hash"], c)   # dedup identical machine code
            if not mine:
                print(f"<!-- {label} {k}: no program timed at both sizes -->")
                continue
            score = lambda c: math.sqrt(c["small"] * c["large"])
            ranked = sorted(mine.values(), key=score)
            for role, c in (("best", ranked[-1]), ("median", ranked[(len(ranked) - 1) // 2])):
                cell = next(pp for pp in data.programs if pp["run"] == run and pp.get("hash") == c["hash"]
                            and pp["kernel"] == k and pp.get("model") == model)
                sel.append({"label": label, "role": role, "run": run, "model": model, "kernel": k, "hash": c["hash"],
                            "file": cell["file"] if os.path.isabs(cell["file"]) else os.path.join(cell["run_dir"], "code", os.path.basename(cell["file"])), "cell": cell["cell"], "n_programs": len(mine),
                            "speedup_small": c["small"], "speedup_large": c["large"]})
    for k in KERNELS:
        for v in BASE:
            sel.append({"label": v, "role": "baseline", "kernel": k, "variant": v, "hash": data.base_hash[k, v]})
        if (k, "openblas") in lib.base_hash:
            sel.append({"label": "openblas", "role": "baseline", "kernel": k, "variant": "openblas",
                        "hash": lib.base_hash[k, "openblas"]})
    json.dump(sel, open(a.out, "w"), indent=1)

    # existing counters, per call (median over samples; baselines: median over sessions' baseline measurements)
    print("# Existing counters (results/perf, perf_lib), per call\n")
    print("Counters: cycles, instructions, branch misses (PERF_COUNT_HW_BRANCH_MISSES), L1D read misses "
          "(HW_CACHE L1D read miss), L2 misses (PERF_COUNT_HW_CACHE_MISSES = Zen 2 event 0x64 umask 0x09, demand "
          "data-cache read and instruction-fetch L2 misses; no prefetches). User mode only.\n")
    for size in SIZES:
        rows = []
        for s in sel:
            k = s["kernel"]
            if s["role"] == "baseline":
                d = lib if s["variant"] == "openblas" else data
                cnt = d.base_counts.get((k, s["variant"], size)) or {}
                t = d.base.get((k, s["variant"], size))
                ref = d.ref(k, size)
            else:
                cnt = data.counts(s["hash"], k, size) or {}
                r = data.job.get((s["hash"], k, size))
                t, ref = (r["med_ns"] if r else None), data.ref(k, size)
            if not cnt or t is None:
                rows.append([k, s["label"], s["role"], "-", "-", "-", "-", "-", "-", "-"])
                continue
            g = lambda n: cnt.get(n)
            ipc = g("instructions") / g("cycles") if g("cycles") else float("nan")
            rows.append([k, s["label"], s["role"], f"{t / 1e6:.4g}", f"{ref / t:.2f}" if ref else "-",
                         f"{g('instructions'):.4g}", f"{ipc:.2f}", f"{g('branch_misses'):.4g}",
                         f"{g('l1d_misses'):.4g}", f"{g('l2_misses'):.4g}"])
        print(f"## {size}\n")
        table(["kernel", "program", "role", "ms/call", "speedup vs gcc-O2-v3", "instructions", "IPC",
               "branch misses", "L1D misses", "L2 misses"], rows)
        print()


if __name__ == "__main__":
    main()
