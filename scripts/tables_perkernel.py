import sys
import tables_common as t
from tables_paper import parse_table

data, cells = load = t.load()
models = [("Claude Opus 5", t.CL, "claude-opus-5@thinking-on"), ("Claude Opus 5.5", t.CL, "claude-opus-5-5@thinking-on"),
          ("Kimi-K3", t.FU, "moonshotai/Kimi-K3"), t.SONNET]
paper = parse_table("appendix.tex", "tab:perkernel")
names = ["O3/O2 s", "O3/O2 l"] + [f"{m[0]} {s}" for m in models for s in "sl"]
rows = 0
off = []
for k, pv in paper.items():
    pv = [float(x) for x in pv]
    mine = [data.ref(k, s) / data.base[k, "gcc-O3-native", s] for s in t.SIZES]
    for _, run, model in models:
        cs = t.select(cells, run, model)
        pk = {s: t.per_kernel(cs, s) for s in t.SIZES}
        mine += [pk[s][k] / t.o3(data, k, s) if k in pk[s] else float("nan") for s in t.SIZES]
    rows += len(pv)
    off += [(k, names[i], m, q) for i, (m, q) in enumerate(zip(mine, pv)) if abs(m - q) > 0.0151]
print(f"{len(paper)} kernels, {rows} cells compared, {len(off)} differ by more than 0.015 (rounding)\n")
print("| kernel | column | recomputed | paper | ratio |\n|---|---|---|---|---|")
for k, n, m, q in off:
    print(f"| {k} | {n} | {m:.2f} | {q:.2f} | {m / q:.3f} |")
