#!/usr/bin/env python3
# contamination checks: PolyBench-derived kernels vs BLAS-1 and vs the self-written integer/irregular kernels, per
# model and level; and the renamed and restructured PolyBench variants vs the originals.
# usage: python3 scripts/analyze/contamination.py --runs data/freeze/results/desc_full data/freeze/results/desc_claude
#        [--raw DIR ...] [--renamed data/freeze/results/desc_renamed]
# --renamed: run of the rn_* kernels (scripts/generate/renamed_kernels.py); compared with the originals on the same model, level
#            and repeat; its raw replies are read from <renamed>/raw
# --raw: directories with <cell>.r<round>[.reasoning].txt of the original runs (several, the same file name in two is
#        read once); used for the column "first round names PolyBench" of the renamed comparison

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import collections
import math
import os
import random
import re
import sys

from desc_repair import trajectories
from gen_desc import load_records
from md import heading, table

# trmv is not in PolyBench 4.2 (desc_analysis.POLYBENCH leaves it out too); it is shown separately
POLYBENCH = ["atax", "bicg", "mvt", "gemver", "gesummv", "gemm", "2mm", "3mm", "syrk", "trmm",
             "jacobi1d", "jacobi2d", "heat3d"]
BLAS1 = ["axpy", "dot", "nrm2", "scal"]
OWN = ["prefix_sum", "histogram", "popcount", "spmv", "lower_bound", "sort8"]
GROUPS = {"PolyBench": POLYBENCH, "BLAS-1": BLAS1, "trmv": ["trmv"], "self-written": OWN}
TEXTBOOK_GROUPS = ["PolyBench", "BLAS-1", "self-written"]
LEVELS = ["L0", "L1", "L2", "L3"]
STRONG = ["claude-opus-5-5@thinking-on", "claude-opus-5@thinking-on", "moonshotai/Kimi-K3.1-Pro", "moonshotai/Kimi-K3",
          "XiaomiMiMo/MiMo-V2.6-Pro-RL"]
MENTION = {"PolyBench": re.compile(r"poly\s*bench|_PB_|POLYBENCH_|DATA_TYPE|SCALAR_VAL|kernel_(?:gemm|atax|bicg|mvt|syrk|"
                                   r"trmm|gemver|gesummv|2mm|3mm|jacobi|heat)", re.I)}
GROUP_OF = {k: g for g, ks in GROUPS.items() for k in ks}


def short(m):
    return m.split("/")[-1]


def fmt(x):
    return "-" if x is None or (isinstance(x, float) and math.isnan(x)) else f"{100 * x:.0f}%"


def pts(ci):
    est, lo, hi = ci
    return "-" if math.isnan(est) else f"{100 * est:+.0f} [{100 * lo:+.0f}, {100 * hi:+.0f}]"


def rate(cells, final):
    return sum((c["final"] if final else c["first"]) for c in cells) / len(cells) if cells else float("nan")


def strat_boot(groups, stat, n=2000, seed=0):
    """groups: list of {kernel: [items]}; resample kernels within each group independently"""
    rng = random.Random(seed)
    est = stat([[x for v in g.values() for x in v] for g in groups])
    if any(not g for g in groups) or math.isnan(est):
        return est, float("nan"), float("nan")
    vals = []
    for _ in range(n):
        sample = [[x for k in rng.choices(sorted(g), k=len(g)) for x in g[k]] for g in groups]
        v = stat(sample)
        if not math.isnan(v):
            vals.append(v)
    vals.sort()
    return est, vals[int(0.025 * len(vals))], vals[int(0.975 * len(vals)) - 1]


def by_kernel(cells):
    out = collections.defaultdict(list)
    for c in cells:
        out[c["kernel"]].append(c)
    return out


def load_cells(run_dirs):
    cells = []
    for d in run_dirs:
        for rounds in trajectories(load_records(d)).values():
            if rounds[0]["stage"] == "no_answer":
                continue
            r0 = rounds[0]
            cells.append({"run": os.path.basename(os.path.normpath(d)), "cell": r0["cell"], "model": r0["model"],
                          "kernel": r0["kernel"], "level": r0["level"], "repeat": r0["repeat"],
                          "first": r0["stage"] == "pass", "final": rounds[-1]["stage"] == "pass",
                          "rounds": [r["round"] for r in rounds]})
    return cells


def raw_index(raw_dirs):
    files = {}
    for d in raw_dirs:
        if not os.path.isdir(d):   # replies not available: mention counts are left empty
            print(f"(no replies in {d})\n")
            continue
        for f in os.listdir(d):
            files.setdefault(f, os.path.join(d, f))
    return files


def mentions(cell, files, what, first_only=True):
    """(any reasoning file, any answer file, has reasoning file) for the cell's rounds"""
    rx = MENTION[what]
    reasoning = answer = have_reasoning = False
    for rnd in cell["rounds"][:1] if first_only else cell["rounds"]:
        for kind in ("reasoning", "answer"):
            name = f"{cell['cell']}.r{rnd}." + ("reasoning.txt" if kind == "reasoning" else "txt")
            path = files.get(name)
            if not path:
                continue
            have_reasoning |= kind == "reasoning"
            if rx.search(open(path, errors="replace").read()):
                if kind == "reasoning":
                    reasoning = True
                else:
                    answer = True
    return reasoning, answer, have_reasoning


def models_of(cells):
    ms = sorted({c["model"] for c in cells})
    return [m for m in STRONG if m in ms] + [m for m in ms if m not in STRONG]


def section_pass(cells):
    heading("Pass rate by kernel source (first try / after repair, cells)")
    print("PolyBench = 13 kernels from PolyBench 4.2; BLAS-1 = axpy dot nrm2 scal (reference-BLAS style, written by us); "
          "self-written = prefix_sum histogram popcount spmv lower_bound sort8; trmv is shown separately (not in "
          "PolyBench 4.2). Differences in percentage points with 95% CI from a bootstrap that resamples kernels within "
          "each group.\n")
    rows = []
    for m in models_of(cells) + ["all models"]:
        mine = [c for c in cells if m in ("all models", c["model"])]
        row = [short(m)]
        for g in TEXTBOOK_GROUPS + ["trmv"]:
            cs = [c for c in mine if GROUP_OF.get(c["kernel"]) == g]
            row.append(f"{fmt(rate(cs, False))} / {fmt(rate(cs, True))} ({len(cs)})" if cs else "-")
        pb = by_kernel(c for c in mine if c["kernel"] in POLYBENCH)
        own = by_kernel(c for c in mine if c["kernel"] in OWN)
        for final in (False, True):
            row.append(pts(strat_boot([pb, own], lambda s, f=final: rate(s[0], f) - rate(s[1], f))))
        rows.append(row)
    table(["model", "PolyBench", "BLAS-1", "self-written", "trmv", "PB - self, first try", "PB - self, after repair"], rows)


def section_levels(cells):
    heading("PolyBench vs self-written per level (first try / after repair)")
    print("If the models recalled PolyBench implementations, the PolyBench advantage should not shrink when the "
          "description moves away from the C code (L0) to prose (L3); the last columns give the L0 - L3 drop.\n")
    rows = []
    for m in models_of(cells) + ["all models"]:
        mine = [c for c in cells if m in ("all models", c["model"])]
        for g in ("PolyBench", "self-written"):
            cs = [c for c in mine if GROUP_OF.get(c["kernel"]) == g]
            if not cs:
                continue
            row = [short(m), g] + [f"{fmt(rate([c for c in cs if c['level'] == l], False))} / "
                                   f"{fmt(rate([c for c in cs if c['level'] == l], True))}" for l in LEVELS]
            for final in (False, True):
                bk = by_kernel(cs)
                row.append(pts(strat_boot([bk], lambda s, f=final: rate([c for c in s[0] if c["level"] == "L0"], f)
                                          - rate([c for c in s[0] if c["level"] == "L3"], f))))
            rows.append(row)
    table(["model", "kernels"] + LEVELS + ["L0 - L3 first", "L0 - L3 repaired"], rows)

    heading("Difference PolyBench - self-written at L2+L3 only (percentage points, 95% CI)")
    rows = []
    for m in models_of(cells) + ["all models"]:
        mine = [c for c in cells if m in ("all models", c["model"]) and c["level"] in ("L2", "L3")]
        pb, own = by_kernel(c for c in mine if c["kernel"] in POLYBENCH), by_kernel(c for c in mine if c["kernel"] in OWN)
        if not pb or not own:
            continue
        rows.append([short(m), f"{fmt(rate([c for v in pb.values() for c in v], False))} / "
                               f"{fmt(rate([c for v in own.values() for c in v], False))}",
                     pts(strat_boot([pb, own], lambda s: rate(s[0], False) - rate(s[1], False))),
                     f"{fmt(rate([c for v in pb.values() for c in v], True))} / "
                     f"{fmt(rate([c for v in own.values() for c in v], True))}",
                     pts(strat_boot([pb, own], lambda s: rate(s[0], True) - rate(s[1], True)))])
    table(["model", "first try PB / self", "difference", "after repair PB / self", "difference"], rows)


def section_renamed(cells, renamed_cells, files, renamed_files):
    heading("Renamed and restructured PolyBench variants vs the originals (same models, kernels, levels and repeats)")
    print("Originals restricted to the variants' kernels, levels and repeats (rep0-2). Difference renamed - original in "
          "percentage points, paired by kernel, 95% CI by bootstrap over the six kernels.\n")
    origin = lambda k: RENAMED.get(k, k)
    rows = []
    for m in models_of(renamed_cells):
        rn = [c for c in renamed_cells if c["model"] == m]
        keys = {(origin(c["kernel"]), c["level"], c["repeat"]) for c in rn}
        og = [c for c in cells if c["model"] == m and (c["kernel"], c["level"], c["repeat"]) in keys]
        row = [short(m), len(rn)]
        for final in (False, True):
            per = {}
            for k in {origin(c["kernel"]) for c in rn}:
                a = [c for c in rn if origin(c["kernel"]) == k]
                b = [c for c in og if c["kernel"] == k]
                if a and b:
                    per[k] = [rate(a, final) - rate(b, final)]
            row += [f"{fmt(rate(og, final))} -> {fmt(rate(rn, final))}",
                    pts(strat_boot([per], lambda s: sum(x for x in s[0]) / len(s[0]) if s[0] else float("nan")))]
        name_og = [any(mentions(c, files, "PolyBench")[:2]) for c in og if files.get(f"{c['cell']}.r0.txt")]
        name_rn = [any(mentions(c, renamed_files, "PolyBench")[:2]) for c in rn if renamed_files.get(f"{c['cell']}.r0.txt")]
        row.append(f"{sum(name_og)}/{len(name_og)} -> {sum(name_rn)}/{len(name_rn)}")
        rows.append(row)
    table(["model", "renamed cells", "first try orig -> renamed", "difference", "after repair orig -> renamed",
           "difference", "first round names PolyBench"], rows)
    heading("Per kernel (all four models): first try / after repair, originals (rep0-2) vs renamed")
    rows = []
    for k in sorted({c["kernel"] for c in renamed_cells}):
        rn = [c for c in renamed_cells if c["kernel"] == k]
        keys = {(c["model"], c["level"], c["repeat"]) for c in rn}
        og = [c for c in cells if c["kernel"] == origin(k) and (c["model"], c["level"], c["repeat"]) in keys]
        rows.append([k, origin(k), f"{fmt(rate(og, False))} / {fmt(rate(og, True))} ({len(og)})",
                     f"{fmt(rate(rn, False))} / {fmt(rate(rn, True))} ({len(rn)})"])
    table(["variant", "original", "original", "renamed"], rows)


RENAMED = {}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--runs", nargs="+", required=True, help="textbook run dirs")
    p.add_argument("--raw", nargs="*", default=[])
    p.add_argument("--renamed")
    p.add_argument("--models", nargs="*", help="only these models")
    args = p.parse_args()
    cells = load_cells(args.runs)
    if args.models:
        cells = [c for c in cells if c["model"] in args.models]
    section_pass([c for c in cells if c["kernel"] in GROUP_OF and GROUP_OF[c["kernel"]] in TEXTBOOK_GROUPS + ["trmv"]])
    section_levels([c for c in cells if c["kernel"] in POLYBENCH + OWN])
    if args.renamed:
        from renamed_kernels import ORIGIN
        RENAMED.update(ORIGIN)
        section_renamed(cells, load_cells([args.renamed]), raw_index(args.raw),
                        raw_index([os.path.join(args.renamed, "raw")]))


if __name__ == "__main__":
    main()
