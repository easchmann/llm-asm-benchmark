#!/usr/bin/env python3
# RQ5: application (desc_spark) and library-grade (desc_lib) kernels against the textbook kernels (desc_full for the
# open-weight models, desc_claude for the Claude models), from the strict endpoint per cell:
#  - tab:spark rows: pass rate on the visible tests (answered cells), difference to textbook (points), strict pass rate
#    (all requested cells);
#  - the drop against the textbook kernels: mean over the variants of (set - textbook), strict and visible, with a 95% CI
#    from resampling the kernels of both sets independently (2000 resamples, seed 0, kernels in sorted order, 2.5% cut from
#    each tail), and the same per variant;
#  - per-variant rates quoted in the text.
# Point estimates are exact fractions; half-up rounding.
# usage: python3 scripts/tables_spark.py [--endpoint FILE] [--out results/tables/spark]

import argparse
import collections
import json
import os
import random
from decimal import Decimal, ROUND_HALF_UP
from fractions import Fraction

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEXTBOOK_RUNS = ("desc_full", "desc_claude")
SETS = [("application kernels", "desc_spark"), ("library-grade kernels", "desc_lib")]
N, SEED = 2000, 0
NAMES = {"claude-opus-5@thinking-on": "Claude Opus 5", "claude-opus-5@thinking-off": "Claude Opus 5 (no thinking)",
         "claude-opus-5-5@thinking-on": "Claude Opus 5.5", "claude-sonnet-5@thinking-on": "Claude Sonnet 5",
         "claude-sonnet-5@thinking-off": "Claude Sonnet 5 (no thinking)",
         "claude-sonnet-5-5@thinking-on": "Claude Sonnet 5.5", "claude-haiku-5-5@thinking-on": "Claude Haiku 5.5",
         "claude-haiku-4-5-20251001@thinking-on": "Claude Haiku 4.5",
         "claude-haiku-4-5-20251001@thinking-off": "Claude Haiku 4.5 (no thinking)",
         "moonshotai/Kimi-K3": "Kimi-K3$^\\ast$", "moonshotai/Kimi-K3.1-Pro": "Kimi-K3.1-Pro",
         "XiaomiMiMo/MiMo-V2.6-Pro-RL": "MiMo-V2.6-Pro-RL", "zai-org/GLM-5.3-Flash": "GLM-5.3-Flash",
         "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B": "Nemotron-3-Ultra", "deepseek-ai/DeepSeek-V4-Flash": "DeepSeek-V4-Flash",
         "Qwen/Qwen3.8-27B@reasoning-none": "Qwen3.8-27B"}


def half_up(x, q="1"):
    if isinstance(x, Fraction):
        return (Decimal(x.numerator) / Decimal(x.denominator)).quantize(Decimal(q), ROUND_HALF_UP)
    return Decimal(repr(float(x))).quantize(Decimal(q), ROUND_HALF_UP)


def signed(x):
    v = half_up(x)
    return f"{'+' if v > 0 else '-' if v < 0 else ''}{abs(v)}"


def ok(c, measure, final):
    if measure == "strict":
        return c["strict_ok"] if final else c["strict_first"]
    return c["final"] if final else c["first"]


def cells_for(c, measure):
    return measure == "strict" or c["state"] == "answered"


def rate(cs, measure, final):
    cs = [c for c in cs if cells_for(c, measure)]
    return Fraction(sum(ok(c, measure, final) for c in cs), len(cs)) if cs else None


def by_kernel(cs):
    out = collections.defaultdict(list)
    for c in cs:
        out[c["kernel"]].append(c)
    return out


def drop(set_cells, text_cells, variants, measure, final):
    """mean over variants of rate(set) - rate(textbook); CI by resampling the kernels of both sets"""
    s_k, t_k = by_kernel(set_cells), by_kernel(text_cells)
    def stat(s, t):
        ds = []
        for v in variants:
            a = rate([c for c in s if c["variant"] == v], measure, final)
            b = rate([c for c in t if c["variant"] == v], measure, final)
            if a is not None and b is not None:
                ds.append(a - b)
        return sum(ds) / len(ds)
    est = stat(set_cells, text_cells)
    rng = random.Random(SEED)
    sk, tk = sorted(s_k), sorted(t_k)
    vals = []
    for _ in range(N):
        s = [c for k in rng.choices(sk, k=len(sk)) for c in s_k[k]]
        t = [c for k in rng.choices(tk, k=len(tk)) for c in t_k[k]]
        vals.append(float(stat(s, t)))
    vals.sort()
    return 100 * est, 100 * vals[int(0.025 * N)], 100 * vals[int(0.975 * N) - 1]


def fmt_ci(d):
    return f"{signed(d[0])} [{signed(d[1])}, {signed(d[2])}]"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--endpoint", default=os.path.join(REPO, "results/rebuild/correctness/strict_endpoint/strict_endpoint.jsonl"))
    ap.add_argument("--out", default=os.path.join(REPO, "results/tables/spark"))
    args = ap.parse_args()
    rows = [json.loads(l) for l in open(args.endpoint)]
    textbook = [r for r in rows if r["run"] in TEXTBOOK_RUNS]
    tex, md = [], ["# Application and library-grade kernels against the textbook kernels", "",
                   f"Source: `{os.path.relpath(args.endpoint, REPO)}`. Visible tests: answered cells; strict: all "
                   "requested cells. Textbook: desc_full (open-weight) and desc_claude (Claude).", ""]
    for title, run in SETS:
        cells = [r for r in rows if r["run"] == run]
        variants = sorted({c["variant"] for c in cells})
        per = {}
        for v in variants:
            s = [c for c in cells if c["variant"] == v]
            t = [c for c in textbook if c["variant"] == v]
            per[v] = {(m, f): (rate(s, m, f), rate(t, m, f)) for m in ("visible", "strict") for f in (False, True)}
        order = sorted(variants, key=lambda v: (-per[v][("visible", False)][0], -per[v][("visible", True)][0]))
        tex.append(f"    \\multicolumn{{7}}{{l}}{{\\emph{{{title}}}}} \\\\")
        md += [f"## {title} ({run})", "",
               "| variant | answered | visible first | repair | textbook first | repair | strict first | repair | textbook strict first | repair | strict drop first [CI] | repair [CI] |",
               "|---|---|---|---|---|---|---|---|---|---|---|---|"]
        for v in order:
            p = per[v]
            vis = [100 * p[("visible", f)][0] for f in (False, True)]
            dif = [100 * (p[("visible", f)][0] - p[("visible", f)][1]) for f in (False, True)]
            st = [100 * p[("strict", f)][0] for f in (False, True)]
            tex.append(f"    {NAMES.get(v, v)} & {half_up(vis[0])} & {half_up(vis[1])} & ${signed(dif[0])}$ & "
                       f"${signed(dif[1])}$ & {half_up(st[0])} & {half_up(st[1])} \\\\")
            s = [c for c in cells if c["variant"] == v]
            t = [c for c in textbook if c["variant"] == v]
            dv = [drop(s, t, [v], "strict", f) for f in (False, True)]
            md.append(f"| {NAMES.get(v, v)} | {sum(c['state'] == 'answered' for c in s)}/{len(s)} | "
                      f"{half_up(vis[0])} | {half_up(vis[1])} | "
                      f"{half_up(100 * p[('visible', False)][1])} | {half_up(100 * p[('visible', True)][1])} | "
                      f"{half_up(st[0])} | {half_up(st[1])} | "
                      f"{half_up(100 * p[('strict', False)][1])} | {half_up(100 * p[('strict', True)][1])} | "
                      f"{fmt_ci(dv[0])} | {fmt_ci(dv[1])} |")
        for v in order:
            s = [c for c in cells if c["variant"] == v and c["state"] == "answered"]
            if len(s) < sum(c["variant"] == v for c in cells):
                r = [100 * Fraction(sum(ok(c, "strict", f) for c in s), len(s)) for f in (False, True)]
                md.append(f"\n{NAMES.get(v, v)}: strict pass rate over the {len(s)} answered cells only: "
                          f"{half_up(r[0])}% first try, {half_up(r[1])}% after repair.")
        md += ["", f"Mean over the {len(variants)} variants of (set - textbook), points:", ""]
        for m in ("strict", "visible"):
            d = [drop(cells, textbook, variants, m, f) for f in (False, True)]
            md.append(f"- {m}: first try {fmt_ci(d[0])}, after repair {fmt_ci(d[1])}")
        md.append("")
        tex.append("    \\midrule")
    tex.pop()
    os.makedirs(args.out, exist_ok=True)
    with open(os.path.join(args.out, "tab_spark_rows.tex"), "w") as f:
        f.write("\n".join(tex) + "\n")
    with open(os.path.join(args.out, "report.md"), "w") as f:
        f.write("\n".join(md) + "\n")
    print("\n".join(md))


if __name__ == "__main__":
    main()
