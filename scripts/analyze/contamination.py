#!/usr/bin/env python3
# contamination checks (review §3.7): PolyBench-derived kernels vs BLAS-1, vs the self-written integer/irregular
# kernels and vs the Spark kernels (original Flash-X port vs the reimplementation), per model and level, for pass
# rates and for speed; and how often the models name PolyBench / Flash-X in their reasoning or answers, and whether
# the cells that do pass more often.
# usage: python3 scripts/analyze/contamination.py --runs data/freeze/results/desc_full data/freeze/results/desc_claude --spark data/freeze/results/desc_spark
#        [--perf data/timing/textbook] [--spark-perf data/timing/application] [--raw DIR ...] [--renamed data/freeze/results/desc_renamed]
# --renamed: run of the rn_* kernels (scripts/generate/renamed_kernels.py); compared with the originals on the same model, level
#            and repeat; its raw replies are read from <renamed>/raw
# --raw: directories with <cell>.r<round>[.reasoning].txt (several, the same file name in two is read once)

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import collections
import math
import os
import random
import re
import sys

from desc_repair import trajectories
from gen_desc import cell_id, load_records
from md import heading, table

# trmv is not in PolyBench 4.2 (desc_analysis.POLYBENCH leaves it out too); it is shown separately
POLYBENCH = ["atax", "bicg", "mvt", "gemver", "gesummv", "gemm", "2mm", "3mm", "syrk", "trmm",
             "jacobi1d", "jacobi2d", "heat3d"]
BLAS1 = ["axpy", "dot", "nrm2", "scal"]
OWN = ["prefix_sum", "histogram", "popcount", "spmv", "lower_bound", "sort8"]
SPARK = ["spark_weno", "spark_riemann", "spark_flattening", "spark_shockdetect", "spark_cfldt", "spark_rkupdate",
         "spark_faceflux"]
NI = ["ni_flattening", "ni_faceflux"]
GROUPS = {"PolyBench": POLYBENCH, "BLAS-1": BLAS1, "trmv": ["trmv"], "self-written": OWN,
          "Spark (Flash-X port)": SPARK, "Spark reimpl.": NI}
TEXTBOOK_GROUPS = ["PolyBench", "BLAS-1", "self-written"]
LEVELS = ["L0", "L1", "L2", "L3"]
STRONG = ["claude-opus-5-5@thinking-on", "claude-opus-5@thinking-on", "moonshotai/Kimi-K3.1-Pro", "moonshotai/Kimi-K3",
          "XiaomiMiMo/MiMo-V2.6-Pro-RL"]
MENTION = {"PolyBench": re.compile(r"poly\s*bench|_PB_|POLYBENCH_|DATA_TYPE|SCALAR_VAL|kernel_(?:gemm|atax|bicg|mvt|syrk|"
                                   r"trmm|gemver|gesummv|2mm|3mm|jacobi|heat)", re.I),
           "Flash-X": re.compile(r"flash-?x\b|\bflash\s*(?:code|4|5)\b|\bhy_[a-z]|spark\s+(?:solver|hydro)", re.I)}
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


def section_spark(cells):
    heading("Spark: Flash-X port vs reimplementation (first try / after repair, cells)")
    print("flattening and faceflux exist in both versions (same mathematics, different code); the paired columns use "
          "only these two kernels.\n")
    rows = []
    for m in models_of(cells) + ["all models"]:
        mine = [c for c in cells if m in ("all models", c["model"])]
        sp = [c for c in mine if c["kernel"] in SPARK]
        ni = [c for c in mine if c["kernel"] in NI]
        if not sp:
            continue
        pair_sp = [c for c in sp if c["kernel"] in ("spark_flattening", "spark_faceflux")]
        rows.append([short(m), f"{fmt(rate(sp, False))} / {fmt(rate(sp, True))} ({len(sp)})",
                     f"{fmt(rate(ni, False))} / {fmt(rate(ni, True))} ({len(ni)})",
                     f"{fmt(rate(pair_sp, False))} / {fmt(rate(pair_sp, True))}",
                     f"{fmt(rate(ni, False))} / {fmt(rate(ni, True))}"] +
                    [f"{fmt(rate([c for c in mine if c['kernel'] == k], False))} / "
                     f"{fmt(rate([c for c in mine if c['kernel'] == k], True))}"
                     for k in ("spark_flattening", "ni_flattening", "spark_faceflux", "ni_faceflux")])
    table(["model", "all 7 Flash-X port", "both reimpl.", "port (flat.+faceflux)", "reimpl. (flat.+faceflux)",
           "spark_flattening", "ni_flattening", "spark_faceflux", "ni_faceflux"], rows)


COMPILERS_O3 = ["gcc-O3-native", "clang-O3-native"]


def best_o3(data, kernel, size):
    ref = data.ref(kernel, size)
    ts = [data.base.get((kernel, v, size)) for v in COMPILERS_O3]
    ts = [t for t in ts if t]
    return ref / min(ts) if ref and ts else None


def section_speed(cells, perf, spark_perf):
    import desc_perf
    groups = []
    data = desc_perf.Data(perf, "med")
    tcells = desc_perf.cells_of(cells["textbook_dirs"], data)
    for c in tcells:
        c["data"], c["cell"] = data, cell_id(c["kernel"], c["level"], c["model"], c["repeat"])
    groups += [(g, [c for c in tcells if GROUP_OF.get(c["kernel"]) == g]) for g in TEXTBOOK_GROUPS]
    if spark_perf and cells["spark_dirs"]:
        sdata = desc_perf.Data(spark_perf, "med")
        scells = desc_perf.cells_of(cells["spark_dirs"], sdata)
        for c in scells:
            c["data"], c["cell"] = sdata, cell_id(c["kernel"], c["level"], c["model"], c["repeat"])
        groups += [(g, [c for c in scells if GROUP_OF.get(c["kernel"]) == g]) for g in ("Spark (Flash-X port)", "Spark reimpl.")]
    models = models_of([c for _, cs in groups for c in cs])
    metrics = [
        ("speedup over gcc -O2 -march=x86-64-v3", lambda c, size: c[size]),
        ("speed relative to the faster of gcc -O3 and clang -O3 -march=native (1.00x = as fast as the best compiler)",
         lambda c, size: c[size] / b if c[size] and (b := best_o3(c["data"], c["kernel"], size)) else None),
    ]
    heading("Compiler headroom per kernel group: speedup of the best -O3 compiler over gcc -O2 -march=x86-64-v3")
    rows = []
    for g, cs in groups:
        ks = sorted({c["kernel"] for c in cs})
        if not ks:
            continue
        d = cs[0]["data"]
        rows.append([g, len(ks)] + [f"{desc_perf.geomean(b for k in ks if (b := best_o3(d, k, size))):.2f}x" for size in ("small", "large")])
    table(["kernels", "n", "small", "large"], rows)
    for title, value in metrics:
        heading(f"Speed of passing code by kernel source: {title}, geomean [95% CI]")
        print("Kernels weighted equally (geomean over kernels of the per-kernel geomean), CI by bootstrap over kernels "
              "(within each group for the ratio). Final passing cells with an ok timing at that size; n = timed passing "
              "cells. Textbook and Spark timings come from different sessions on the same core.\n")
        for size in ("small", "large"):
            rows = []
            for m in models + ["all models"]:
                row = [short(m)]
                pb_bk = None
                for g, cs in groups:
                    ok = [c for c in cs if m in ("all models", c["model"]) and c["passed"] and c["hash"]
                          and c[size + "_status"] != "missing"]
                    bk = desc_perf.by_kernel(ok, size, value=lambda c: value(c, size))
                    if g == "PolyBench":
                        pb_bk = bk
                    ci = desc_perf.bootstrap(bk, desc_perf.kernel_geomean)
                    row.append(f"{desc_perf.fmt_ci(ci)} ({len(ok)})" if ok else "-")
                    if g == "self-written":
                        tag = lambda d: {k: [(k, v) for v in vs] for k, vs in d.items() if vs}
                        r = strat_boot([tag(pb_bk), tag(bk)], geo_ratio, n=1000) if bk and pb_bk else (float("nan"),) * 3
                        row.append("-" if math.isnan(r[0]) else f"{r[0]:.2f}x [{r[1]:.2f}, {r[2]:.2f}]")
                rows.append(row)
            print(f"**{size}**\n")
            table(["model"] + [g for g, _ in groups[:3]] + ["PolyBench / self-written"] + [g for g, _ in groups[3:]], rows)
    heading("Per kernel (all models): geomean speed of passing code relative to gcc -O2-v3 and to the best -O3 compiler")
    rows = []
    for g, cs in groups:
        for k in sorted({c["kernel"] for c in cs}):
            kc = [c for c in cs if c["kernel"] == k and c["passed"] and c["hash"]]
            row = [g, k]
            for size in ("small", "large"):
                for _, value in metrics:
                    vs = [v for c in kc if (v := value(c, size))]
                    row.append(f"{desc_perf.geomean(vs):.2f}x" if vs else "-")
            rows.append(row)
    table(["group", "kernel", "small vs O2", "small vs best O3", "large vs O2", "large vs best O3"], rows)
    return [c for _, cs in groups for c in cs], metrics


def geo_ratio(samples):
    # samples: two flat lists of speedups tagged with kernel -> per-kernel geomean, geomean over kernels, ratio
    a, b = samples
    return math.exp(mean_log(a) - mean_log(b)) if a and b else float("nan")


def mean_log(items):
    by = collections.defaultdict(list)
    for k, v in items:
        by[k].append(math.log(v))
    return sum(sum(v) / len(v) for v in by.values()) / len(by)


def section_mention_speed(pcells, metrics, files):
    import desc_perf
    heading("PolyBench kernels: speed of cells that name PolyBench vs cells that do not (same model and kernel)")
    print("Geomean over (model, kernel) pairs that have timed passing cells of both kinds of the ratio "
          "geomean(naming) / geomean(not naming), relative to the best -O3 compiler.\n")
    value = metrics[1][1]
    rows = []
    for m in models_of(pcells) + ["all models"]:
        row = [short(m)]
        for size in ("small", "large"):
            ratios = []
            for (mm, k), v in by_pair(c for c in pcells if c["kernel"] in POLYBENCH and m in ("all models", c["model"])
                                      and c["passed"] and c["hash"] and files.get(f"{c['cell']}.r0.txt")).items():
                hit = [x for c in v if any(mentions({**c, "rounds": [0]}, files, "PolyBench")[:2]) and (x := value(c, size))]
                no = [x for c in v if not any(mentions({**c, "rounds": [0]}, files, "PolyBench")[:2]) and (x := value(c, size))]
                if hit and no:
                    ratios.append(desc_perf.geomean(hit) / desc_perf.geomean(no))
            row.append(f"{desc_perf.geomean(ratios):.2f}x ({len(ratios)} pairs)" if ratios else "-")
        if row[1] != "-" or row[2] != "-":
            rows.append(row)
    table(["model", "small: naming / not", "large: naming / not"], rows)


def by_pair(cells):
    out = collections.defaultdict(list)
    for c in cells:
        out[c["model"], c["kernel"]].append(c)
    return out


def section_mentions(cells, files):
    heading("Do the models name the source? Cells whose first-round reasoning or answer names PolyBench / Flash-X")
    print("Searched: 'PolyBench', PolyBench macros (_PB_, DATA_TYPE, SCALAR_VAL, POLYBENCH_), kernel_<name>; "
          "'Flash-X', 'hy_*', 'Spark solver/hydro'. Reasoning text is stored for the open-weight models that return it; "
          "for the Claude models only the answer is stored. Share of cells with a stored first-round file.\n")
    rows = []
    for m in models_of(cells):
        mine = [c for c in cells if c["model"] == m]
        row = [short(m)]
        for g, what in (("PolyBench", "PolyBench"), ("BLAS-1", "PolyBench"), ("self-written", "PolyBench"),
                        ("Spark (Flash-X port)", "Flash-X"), ("Spark reimpl.", "Flash-X")):
            cs = [c for c in mine if GROUP_OF.get(c["kernel"]) == g]
            hits = [mentions(c, files, what) for c in cs]
            stored = [h for h, c in zip(hits, cs) if files.get(f"{c['cell']}.r0.txt")]
            if not stored:
                row.append("-")
                continue
            nr = sum(h[2] for h in stored)
            row.append(f"{sum(h[0] for h in stored)}/{nr} R, {sum(h[1] for h in stored)}/{len(stored)} A")
        rows.append(row)
    table(["model", "PolyBench kernels", "BLAS-1", "self-written", "Spark port", "Spark reimpl."], rows)

    heading("PolyBench kernels: mentions per level, and first-try pass rate of cells that name PolyBench vs those that do not")
    print("Pass-rate difference within model and kernel (cells that name PolyBench minus cells that do not, averaged "
          "over the kernels that have both), so kernel difficulty does not enter.\n")
    rows = []
    for m in models_of(cells):
        cs = [c for c in cells if c["model"] == m and c["kernel"] in POLYBENCH and files.get(f"{c['cell']}.r0.txt")]
        if not cs:
            continue
        hit = {c["cell"]: any(mentions(c, files, "PolyBench")[:2]) for c in cs}
        if not any(hit.values()):
            continue
        per_level = [f"{sum(hit[c['cell']] for c in cs if c['level'] == l)}/{sum(c['level'] == l for c in cs)}" for l in LEVELS]
        diffs, dfin = [], []
        for k, v in by_kernel(cs).items():
            y = [c for c in v if hit[c["cell"]]]
            n = [c for c in v if not hit[c["cell"]]]
            if y and n:
                diffs.append(rate(y, False) - rate(n, False))
                dfin.append(rate(y, True) - rate(n, True))
        yes = [c for c in cs if hit[c["cell"]]]
        no = [c for c in cs if not hit[c["cell"]]]
        rows.append([short(m)] + per_level +
                    [f"{fmt(rate(yes, False))} / {fmt(rate(no, False))}",
                     f"{100 * sum(diffs) / len(diffs):+.0f} pts ({len(diffs)} kernels)" if diffs else "-",
                     f"{fmt(rate(yes, True))} / {fmt(rate(no, True))}",
                     f"{100 * sum(dfin) / len(dfin):+.0f} pts" if dfin else "-"])
    table(["model"] + [f"{l} naming" for l in LEVELS] +
          ["first try: naming / not", "within kernel", "after repair: naming / not", "within kernel"], rows)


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
    p.add_argument("--spark", nargs="*", default=[])
    p.add_argument("--perf")
    p.add_argument("--spark-perf")
    p.add_argument("--raw", nargs="*", default=[])
    p.add_argument("--renamed")
    p.add_argument("--models", nargs="*", help="only these models")
    args = p.parse_args()
    cells = load_cells(args.runs + args.spark)
    if args.models:
        cells = [c for c in cells if c["model"] in args.models]
    section_pass([c for c in cells if c["kernel"] in GROUP_OF and GROUP_OF[c["kernel"]] in TEXTBOOK_GROUPS + ["trmv"]])
    section_levels([c for c in cells if c["kernel"] in POLYBENCH + OWN])
    section_spark([c for c in cells if c["kernel"] in SPARK + NI])
    pcells = None
    if args.perf:
        pcells, metrics = section_speed({"textbook_dirs": args.runs, "spark_dirs": args.spark}, args.perf, args.spark_perf)
    if args.raw:
        files = raw_index(args.raw)
        section_mentions(cells, files)
        if pcells:
            section_mention_speed(pcells, metrics, files)
    if args.renamed:
        from renamed_kernels import ORIGIN
        RENAMED.update(ORIGIN)
        section_renamed(cells, load_cells([args.renamed]), raw_index(args.raw),
                        raw_index([os.path.join(args.renamed, "raw")]))


if __name__ == "__main__":
    main()
