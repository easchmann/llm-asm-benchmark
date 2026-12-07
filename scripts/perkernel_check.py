#!/usr/bin/env python3
# Per-kernel speed table of the paper (tab:perkernel, speedup over gcc -O3 per kernel, geomean over the passing cells,
# small and large size) recomputed from the main timings, and the cells that differ from the paper's table.
# usage: python3 scripts/perkernel_check.py [--paper SECTIONS/appendix.tex] > report.md
import argparse
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from desc_perf import Data, cells_of, geomean  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOME = os.path.expanduser("~")
FREEZE = os.path.join(os.environ.get("FREEZE_DIR", os.path.join(REPO, "freeze")), "results")
MODELS = [("desc_claude", "claude-opus-5@thinking-on", "Claude Opus 5"),
          ("desc_claude", "claude-opus-5-5@thinking-on", "Claude Opus 5.5"),
          ("desc_full", "moonshotai/Kimi-K3", "Kimi-K3"),
          ("desc_claude", "claude-sonnet-5-5@thinking-on", "Claude Sonnet 5.5")]
SIZES = ["small", "large"]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--paper", default=os.path.join(os.environ.get("PAPER_SECTIONS", "paper/sections"), "appendix.tex"))
    p.add_argument("--perf", default=os.path.join(HOME, "llm-asm-benchmark", "results", "perf"))
    p.add_argument("--tol", type=float, default=0.0151, help="differences up to this are rounding")
    a = p.parse_args()
    data = Data(a.perf, "med")
    cells = cells_of([os.path.join(FREEZE, r) for r in ("desc_claude", "desc_full")], data)
    tex = open(a.paper).read()
    body = tex[tex.index("label{tab:perkernel}"):]
    body = body[:body.index("\\end{tabular}")]
    paper = {}
    for line in body.splitlines():
        m = re.match(r"\s*([\w\\_]+) & (.*?)\\\\", line)
        if m and m.group(1) != "kernel" and re.search(r"\d\.\d\d", line):
            paper[m.group(1).replace("\\_", "_")] = [float(x) for x in m.group(2).split("&")]
    names = ["O3/O2 small", "O3/O2 large"] + [f"{m[2]} {s}" for m in MODELS for s in SIZES]
    print("# Per-kernel speed over gcc -O3 (main timings) against the table of the paper\n")
    rows, off = 0, []
    for k, pv in paper.items():
        mine = [data.ref(k, s) / data.base[k, "gcc-O3-native", s] for s in SIZES]
        for run, model, _ in MODELS:
            for s in SIZES:
                xs = [c[s] for c in cells if (c["run"], c["model"], c["kernel"]) == (run, model, k) and c["passed"] and c[s]]
                mine.append(geomean(xs) / (data.ref(k, s) / data.base[k, "gcc-O3-native", s]) if xs else float("nan"))
        rows += len(pv)
        off += [(k, names[i], m, q) for i, (m, q) in enumerate(zip(mine, pv)) if abs(m - q) > a.tol]
    print(f"{len(paper)} kernels, {rows} cells compared; {len(off)} differ by more than {a.tol}.\n")
    print("| kernel | column | main timings | paper |\n|---|---|---|---|")
    for k, n, m, q in off:
        print(f"| {k} | {n} | {m:.2f} | {q:.2f} |")


if __name__ == "__main__":
    main()
