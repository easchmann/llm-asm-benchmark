#!/usr/bin/env python3
# Transformed-C controls from perf_run.py --extra-programs sessions (scripts/xform_extras.py), linked to the main
# timings through gcc -O2 of each session: speed over gcc -O2 = (median gcc -O2 time of the control sessions) / time.
#   1. per kernel and size: times of the C builds, the control (fastest of the transformed and the reference builds
#      gcc -O3, gcc -O3 -ffast-math, clang -O3), session-to-session spread
#   2. the table of the paper (tab:xform): xC/O3 and, per model, geomean speed over gcc -O3 and over the control
#   3. the fastest passing assembly of each kernel against the control
# usage: python3 scripts/xform_report.py DIR [--paper SECTIONS/appendix.tex] > DIR/report.md
import argparse
import collections
import json
import math
import os
import re
import statistics
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from desc_perf import Data, cells_of, geomean  # noqa: E402
from perf_run import REFERENCE, SIZES, final, load_timings, valid_rows  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOME = os.path.expanduser("~")
MAIN = os.path.join(HOME, "llm-asm-benchmark", "results", "perf")
FREEZE = os.path.join(os.environ.get("FREEZE_DIR", os.path.join(REPO, "freeze")), "results")
MODELS = [("desc_claude", "claude-opus-5@thinking-on", "Claude Opus 5"),
          ("desc_claude", "claude-opus-5-5@thinking-on", "Claude Opus 5.5"),
          ("desc_full", "moonshotai/Kimi-K3", "Kimi-K3")]
ORDER = ["2mm", "3mm", "trmm", "gemm", "syrk", "bicg", "mvt", "atax", "gemver", "gesummv", "sort8", "dot", "nrm2"]
REFERENCE_BUILDS = ["gcc-O3-native", "gcc-O3-native-fastmath", "clang-O3-native"]


def paper_table(path):
    text = open(path).read()
    body = text[text.index("\\label{tab:xform}"):]
    body = body[:body.index("\\end{tabular}")]
    out = {}
    for line in body.splitlines():
        m = re.match(r"\s*(\w+) & (.*?)\\\\", line)
        if m and m.group(1) in ORDER:
            out[m.group(1)] = [tuple(float(x) for x in cell.split("/")) for cell in m.group(2).split("&")]
    return out


def main():
    p = argparse.ArgumentParser()
    p.add_argument("dir")
    p.add_argument("--paper", default=os.path.join(os.environ.get("PAPER_SECTIONS", "paper/sections"), "appendix.tex"))
    a = p.parse_args()
    rows = load_timings(a.dir)
    envs = [r for r in rows if r.get("type") == "env"]
    good = [r for r in valid_rows(rows) if r["role"] in ("baseline", "canary", "baseline_end") and r["status"] == "ok"
            and not r["contended"]]
    programs = [json.loads(l) for l in open(os.path.join(a.dir, "programs.jsonl"))]
    variant_hash = {(p["kernel"], p["variant"]): p["hash"] for p in programs if p["run"] == "baseline" and p.get("hash")}
    series = collections.defaultdict(lambda: collections.defaultdict(list))   # (hash, kernel, size) -> session -> ns
    for r in good:
        series[r["hash"], r["kernel"], r["size"]][r["session"]].append(r["med_ns"])
    med = lambda k, v, s: statistics.median(x for xs in series[variant_hash[k, v], k, s].values() for x in xs) \
        if (k, v) in variant_hash and series.get((variant_hash[k, v], k, s)) else None
    print(f"# Transformed-C controls\n\n{len(envs)} sessions: " + ", ".join(f"{e['session']} (kernel {e['kernel']}, "
          f"{e['gcc'].split(')')[-1].strip() or e['gcc']})" for e in envs) + "\n")

    kernels = [k for k in ORDER if any((k, v) in variant_hash for v in ("gcc-O2-v3",))]
    xforms = {k: sorted(v for kk, v in variant_hash if kk == k and v.startswith("xform")) for k in kernels}
    control, control_name, ref = {}, {}, {}
    print("## Times (median over all timings of the sessions), ms\n")
    print("| kernel | size | gcc -O2 | gcc -O3 | -O3 fast-math | clang -O3 | transformed C builds | control (build) | spread of gcc -O2 between sessions |")
    print("|---|---|---|---|---|---|---|---|---|")
    for k in kernels:
        for s in SIZES:
            r2 = med(k, REFERENCE, s)
            ref[k, s] = r2
            cands = {v: med(k, v, s) for v in REFERENCE_BUILDS + xforms[k] if med(k, v, s)}
            best = min(cands, key=cands.get) if cands else None
            control[k, s], control_name[k, s] = (cands[best], best) if best else (None, None)
            per = [statistics.median(xs) for xs in series[variant_hash[k, REFERENCE], k, s].values()]
            spread = f"{100 * (max(per) / min(per) - 1):.1f}% over {len(per)}" if len(per) > 1 else "-"
            xs = ", ".join(f"{v.replace('-native', '').replace('-fastmath', '-fm')} {cands[v] / 1e6:.4g}" for v in xforms[k] if v in cands)
            f = lambda v: f"{med(k, v, s) / 1e6:.4g}" if med(k, v, s) else "-"
            print(f"| {k} | {s} | {r2 / 1e6:.4g} | {f('gcc-O3-native')} | {f('gcc-O3-native-fastmath')} | {f('clang-O3-native')} | "
                  f"{xs} | {control[k, s] / 1e6:.4g} ({control_name[k, s]}) | {spread} |")

    data = Data(MAIN, "med")
    cells = cells_of([os.path.join(FREEZE, r) for r in sorted({m[0] for m in MODELS} | {"desc_thinking"})], data)
    sp = lambda k, v, s: ref[k, s] / med(k, v, s) if med(k, v, s) else None      # speed over gcc -O2, control sessions
    main_o3 = {(k, s): data.ref(k, s) / data.base[k, "gcc-O3-native", s] for k in kernels for s in SIZES}
    print("\n## Agreement of the control sessions with the main sessions (gcc -O3 over gcc -O2)\n")
    print("| kernel | size | main | control sessions |\n|---|---|---|---|")
    drift = []
    for k in kernels:
        for s in SIZES:
            new = sp(k, "gcc-O3-native", s)
            drift.append(new / main_o3[k, s])
            print(f"| {k} | {s} | {main_o3[k, s]:.2f} | {new:.2f} |")
    print(f"\nRatio control / main: median {statistics.median(drift):.3f}, min {min(drift):.3f}, max {max(drift):.3f} "
          f"over {len(drift)} kernel-size pairs.\n")

    paper = paper_table(a.paper) if os.path.exists(a.paper) else {}
    table = {}
    print("## Table of the appendix (small / large)\n")
    print("xC/O3 = control over gcc -O3 on the reference; O3 = geomean speed of a model's passing cells over gcc -O3; "
          "xC = the same over the control. Each cell: this run (paper).\n")
    head = ["kernel", "xC/O3"] + [f"{m[2]} {c}" for m in MODELS for c in ("O3", "xC")]
    print("| " + " | ".join(head) + " |\n|" + "---|" * len(head))
    for k in kernels:
        line, vals = [k], []
        xc_o3 = [control_name[k, s] and (ref[k, s] / control[k, s]) / main_o3[k, s] for s in SIZES]
        vals.append(xc_o3)
        for run, model, _ in MODELS:
            o3, xc = [], []
            for s in SIZES:
                xs = [c[s] for c in cells if (c["run"], c["model"], c["kernel"]) == (run, model, k) and c["passed"] and c[s]]
                g = geomean(xs) if xs else float("nan")
                o3.append(g / main_o3[k, s])
                xc.append(g / (ref[k, s] / control[k, s]))
            vals += [o3, xc]
        table[k] = vals
        pp = paper.get(k)
        cell = lambda i: f"{vals[i][0]:.1f} / {vals[i][1]:.1f}" + (f" ({pp[i][0]} / {pp[i][1]})" if pp else "")
        print("| " + " | ".join([k] + [cell(i) for i in range(len(vals))]) + " |")
    if paper:
        diffs = [(k, i, s, table[k][i][s], paper[k][i][s]) for k in table if k in paper for i in range(7) for s in range(2)]
        off = [d for d in diffs if abs(d[3] - d[4]) > 0.051 + 0.01 * d[4]]
        print(f"\nCells differing from the paper by more than rounding (0.05 plus 1%): {len(off)} of {len(diffs)}.\n")
        print("| column | kernel | size | this run | paper |\n|---|---|---|---|---|")
        names = ["xC/O3"] + [f"{m[2]} {c}" for m in MODELS for c in ("O3", "xC")]
        for k, i, s, mine, theirs in sorted(off, key=lambda d: -abs(d[3] / d[4] - 1))[:40]:
            print(f"| {names[i]} | {k} | {SIZES[s]} | {mine:.2f} | {theirs} |")
        o3_only = [d for d in diffs if d[1] in (1, 3, 5)]
        print(f"\nThe model O3 columns do not use the control sessions (main timings only): "
              f"{sum(abs(d[3] - d[4]) > 0.051 + 0.01 * d[4] for d in o3_only)} of {len(o3_only)} cells differ from the paper.")

    print("\n## Fastest passing assembly against the control (speed over gcc -O2, main timings; control from the control sessions)\n")
    print("| kernel | size | fastest asm | model | control | asm / control | asm / gcc -O3 (main) |\n|---|---|---|---|---|---|---|")
    asm = [c for c in cells if c["passed"] and c["lang"] == "asm"]
    for k in kernels:
        for s in SIZES:
            best = max((c for c in asm if c["kernel"] == k and c[s]), key=lambda c: c[s], default=None)
            if not best:
                continue
            ctl = ref[k, s] / control[k, s]
            print(f"| {k} | {s} | {best[s]:.2f} | {best['model'].split('/')[-1]} ({best['run']}) | {ctl:.2f} ({control_name[k, s]}) | "
                  f"{best[s] / ctl:.2f} | {best[s] / main_o3[k, s]:.2f} |")


if __name__ == "__main__":
    main()
