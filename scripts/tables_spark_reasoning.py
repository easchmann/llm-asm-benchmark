#!/usr/bin/env python3
# Reasoning and description-level numbers of the application-kernel results (RQ5, paragraph after tab:spark), from
# the strict endpoint per cell (results/rebuild/correctness/strict_endpoint/strict_endpoint.jsonl):
#  - thinking on - off for the three Claude models run both ways, strict pass rate, first try and after repair,
#    application kernels (with a 95% CI) and textbook kernels (point estimate);
#  - first-try pass rate per description level over all cells of the application run, strict and visible tests.
# Strict rate: over all requested cells (unanswered cells fail). Visible tests: over the answered cells, as in tab:spark.
# CI: bootstrap over kernels, paired by cell (kernel, level, repeat), 2000 resamples, seed 0, kernels in sorted order,
# percentile with 2.5% cut from each tail (indices 50 and 1949). Point estimates are exact fractions; half-up rounding.
# usage: python3 scripts/tables_spark_reasoning.py [--endpoint FILE] [--out results/tables/spark_reasoning]

import argparse
import collections
import json
import os
import random
from decimal import Decimal, ROUND_HALF_UP
from fractions import Fraction

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PAIRS = [("Sonnet 5", "claude-sonnet-5"), ("Opus 5", "claude-opus-5"), ("Haiku 4.5", "claude-haiku-4-5-20251001")]
LEVELS = ["L0", "L1", "L2", "L3"]
N, SEED = 2000, 0


def half_up(x, q="1"):
    if isinstance(x, Fraction):
        return (Decimal(x.numerator) / Decimal(x.denominator)).quantize(Decimal(q), ROUND_HALF_UP)
    return Decimal(repr(float(x))).quantize(Decimal(q), ROUND_HALF_UP)


def signed(x, q="1"):
    v = half_up(x, q)
    return f"{'+' if v >= 0 else '-'}{abs(v)}"


def strict(c, final):
    return c["strict_ok"] if final else c["strict_first"]


def visible(c, final):
    return c["final"] if final else c["first"]


def thinking_delta(cells, base, final):
    on = {(c["kernel"], c["level"], c["repeat"]): c for c in cells if c["variant"] == base + "@thinking-on"}
    off = {(c["kernel"], c["level"], c["repeat"]): c for c in cells if c["variant"] == base + "@thinking-off"}
    pairs = [(on[k], off[k]) for k in sorted(on.keys() & off.keys())]
    by_kernel = collections.defaultdict(list)
    for p in pairs:
        by_kernel[p[0]["kernel"]].append(p)
    stat = lambda ps: Fraction(sum(strict(a, final) - strict(b, final) for a, b in ps), len(ps))
    kernels = sorted(by_kernel)
    rng = random.Random(SEED)
    vals = sorted(float(stat([p for k in rng.choices(kernels, k=len(kernels)) for p in by_kernel[k]])) for _ in range(N))
    return 100 * stat(pairs), 100 * vals[int(0.025 * N)], 100 * vals[int(0.975 * N) - 1], len(pairs)


def level_rates(cells, ok, answered_only):
    """first-try pass rate per level, pooled over the cells of all variants (for the strict rate over all requested
    cells this equals the mean over variants, since every variant has the same number of requested cells)"""
    out = {}
    for lv in LEVELS:
        cs = [c for c in cells if c["level"] == lv and (not answered_only or c["state"] == "answered")]
        out[lv] = 100 * Fraction(sum(ok(c, False) for c in cs), len(cs))
    return out, len({c["variant"] for c in cells})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--endpoint", default=os.path.join(REPO, "results/rebuild/correctness/strict_endpoint/strict_endpoint.jsonl"))
    ap.add_argument("--out", default=os.path.join(REPO, "results/tables/spark_reasoning"))
    args = ap.parse_args()
    rows = [json.loads(l) for l in open(args.endpoint)]
    spark = [r for r in rows if r["run"] == "desc_spark"]
    textbook = [r for r in rows if r["run"] == "desc_claude"]
    lines = ["# Reasoning and description level on the application kernels", "",
             f"Source: `{os.path.relpath(args.endpoint, REPO)}`. Strict pass rate over all requested cells.", "",
             "## Thinking on - off (points, paired by cell)", "",
             "| model | | application | cells | textbook | cells |", "|---|---|---|---|---|---|"]
    for name, base in PAIRS:
        for label, final in (("first try", False), ("after repair", True)):
            a = thinking_delta(spark, base, final)
            t = thinking_delta(textbook, base, final)
            lines.append(f"| {name} | {label} | {signed(a[0])} [{signed(a[1])}, {signed(a[2])}] | {a[3]} | "
                         f"{signed(t[0])} [{signed(t[1])}, {signed(t[2])}] | {t[3]} |")
    s, nv = level_rates(spark, strict, answered_only=False)
    v, _ = level_rates(spark, visible, answered_only=True)
    lines += ["", f"## First-try pass rate by description level, all cells of the {nv} variants", "",
              "| | " + " | ".join(LEVELS) + " |", "|---|" + "---|" * len(LEVELS),
              "| strict (all requested cells) | " + " | ".join(f"{half_up(s[l])}%" for l in LEVELS) + " |",
              "| visible tests (answered cells) | " + " | ".join(f"{half_up(v[l])}%" for l in LEVELS) + " |"]
    os.makedirs(args.out, exist_ok=True)
    with open(os.path.join(args.out, "report.md"), "w") as f:
        f.write("\n".join(lines) + "\n")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
