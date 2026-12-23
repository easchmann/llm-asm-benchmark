#!/usr/bin/env python3
# Pass rates (visible tests) of the open-weight models without a plan (desc_full), with their own plan
# (desc_plan) and with the teacher plan (desc_refplan), on the cells answered in all three runs (same model, kernel,
# level, repeat). Delta: difference to no plan in points, 95% CI from a bootstrap over kernels (2000 resamples, seed 0,
# percentile: indices 50 and 1949 of the sorted resamples, i.e. 2.5% cut from each tail; kernels in sorted order; paired
# by cell). Point estimates are exact fractions. Half-up rounding.
# usage: python3 scripts/tables_plan.py [--out results/analysis/plan]
# frozen records: FREEZE_DIR (default freeze/ in the repository)

import argparse
import collections
import os
import random
import sys
from decimal import Decimal, ROUND_HALF_UP
from fractions import Fraction

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
sys.path.insert(0, HERE)
from desc_repair import trajectories  # noqa: E402
from gen_desc import load_records  # noqa: E402

RUNS = ["desc_full", "desc_plan", "desc_refplan"]
MODELS = [("Qwen3.8-27B", "Qwen/Qwen3.8-27B@reasoning-none"), ("DeepSeek-V4-Flash", "deepseek-ai/DeepSeek-V4-Flash"),
          ("Nemotron-3-Ultra", "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B"), ("GLM-5.3-Flash", "zai-org/GLM-5.3-Flash"),
          ("MiMo-V2.6-Pro-RL", "XiaomiMiMo/MiMo-V2.6-Pro-RL"), ("Kimi-K3", "moonshotai/Kimi-K3"),
          ("Kimi-K3.1-Pro", "moonshotai/Kimi-K3.1-Pro")]
N, SEED = 2000, 0


def half_up(x, q):
    if isinstance(x, Fraction):
        return (Decimal(x.numerator) / Decimal(x.denominator)).quantize(Decimal(q), ROUND_HALF_UP)
    return Decimal(repr(float(x))).quantize(Decimal(q), ROUND_HALF_UP)


def signed(x):
    v = half_up(x, "0.1")
    return f"{'+' if v >= 0 else '-'}{abs(v)}"


def answered(run_dir):
    return {(c[0]["model"], c[0]["kernel"], c[0]["level"], c[0]["repeat"]): c
            for c in trajectories(load_records(run_dir)).values() if c[0]["stage"] != "no_answer"}


def passed(cell, final):
    return (cell[-1] if final else cell[0])["stage"] == "pass"


def rate(triples, side, final):
    return Fraction(sum(passed(t[side], final) for t in triples), len(triples))


def delta(triples, side, final):
    by_kernel = collections.defaultdict(list)
    for t in triples:
        by_kernel[t[0][0]["kernel"]].append(t)
    kernels = sorted(by_kernel)
    stat = lambda ts: rate(ts, side, final) - rate(ts, 0, final)
    rng = random.Random(SEED)
    values = sorted(float(stat([t for k in rng.choices(kernels, k=len(kernels)) for t in by_kernel[k]])) for _ in range(N))
    return 100 * stat(triples), 100 * values[int(0.025 * N)], 100 * values[int(0.975 * N) - 1]


def rows(name, triples):
    out = []
    for i, (label, final) in enumerate([("first", False), ("repair", True)]):
        cells = [str(half_up(100 * rate(triples, s, final), "1")) for s in range(3)]
        d1, d2 = delta(triples, 1, final), delta(triples, 2, final)
        ci = lambda d: f"{signed(d[0])} [{signed(d[1])}, {signed(d[2])}]"
        out.append(f"| {name} | {label} | {cells[0]} | {cells[1]} | {ci(d1)} | {cells[2]} | {ci(d2)} |")
    return out, d1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(REPO, "results", "analysis", "plan"))
    args = ap.parse_args()
    freeze = os.environ.get("FREEZE_DIR", os.path.join(REPO, "freeze"))
    runs = [answered(os.path.join(freeze, "results", r)) for r in RUNS]
    keys = sorted(set.intersection(*(set(r) for r in runs)), key=str)
    keys = [k for k in keys if k[0] in {m for _, m in MODELS}]
    triples = [tuple(r[k] for r in runs) for k in keys]
    lines = ["# Pass rates without a plan, with the model's own plan and with the teacher plan", "",
             f"Visible tests, on the {len(keys)} cells answered in all three runs. Differences to no plan in points with "
             "95% bootstrap intervals over kernels (paired by cell). Half-up rounding.", "",
             "| model | | no plan | own plan | own - none | teacher plan | teacher - none |", "|---|---|---|---|---|---|---|"]
    for name, m in MODELS:
        lines += rows(name, [t for t, k in zip(triples, keys) if k[0] == m])[0]
    lines += rows("all", triples)[0]
    os.makedirs(args.out, exist_ok=True)
    with open(os.path.join(args.out, "report.md"), "w") as f:
        f.write("\n".join(lines) + "\n")
    counts = collections.Counter(k[0] for k in keys)
    with open(os.path.join(args.out, "cells.md"), "w") as f:
        f.write(f"# Cells answered in all three runs: {len(keys)}\n\n")
        f.writelines(f"- {name}: {counts[m]}\n" for name, m in MODELS)
    print(f"{len(keys)} cells answered in all three runs")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
