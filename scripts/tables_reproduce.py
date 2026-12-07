import re
import sys

import tables_common as t
import tables_lib as L
import tables_xform as X
from tables_paper import parse_table

TOL = 0.0151
lines = []
P = lines.append
data, cells = t.load()
three = t.FIVE[:3]
sonnet = t.SONNET


def check(name, mine, paper, tol):
    ok = abs(mine - paper) <= tol
    P(f"| {name} | {mine:.3f} | {paper} | {'ok' if ok else 'DIFFERS'} |")
    return ok


P("# Task 1: reproduction of the existing entries\n")
P(f"Cells: {len(cells)} final attempts of desc_claude, desc_full, desc_thinking (final = attempt that finished last by `time`), "
  f"programs timed in the main timings plus the 9 untimed programs (own session). Tolerance for rounding to two decimals: {TOL}.\n")

P("## tab:perkernel (24 kernels x 10 columns, Opus 5, Opus 5.5, Kimi-K3, Sonnet 5.5 and gcc -O3/-O2)\n")
paper = parse_table("appendix.tex", "tab:perkernel")
names = ["O3/O2 s", "O3/O2 l"] + [f"{m[0]} {s}" for m in three + [sonnet] for s in "sl"]
off, n = [], 0
for k, pv in paper.items():
    pv = [float(x) for x in pv]
    mine = [data.ref(k, s) / data.base[k, "gcc-O3-native", s] for s in t.SIZES]
    for _, run, model in three + [sonnet]:
        pk = {s: t.per_kernel(t.select(cells, run, model), s) for s in t.SIZES}
        mine += [pk[s][k] / t.o3(data, k, s) for s in t.SIZES]
    n += len(pv)
    off += [(k, names[i], m, q) for i, (m, q) in enumerate(zip(mine, pv)) if abs(m - q) > TOL]
P(f"{n} cells compared, {len(off)} differ beyond rounding:\n")
P("| kernel | column | recomputed | paper | ratio |\n|---|---|---|---|---|")
for k, c, m, q in off:
    P(f"| {k} | {c} | {m:.2f} | {q:.2f} | {m / q:.3f} |")
P("\n19 of the 23 are 0.3-0.5% (same factor for all four models in a kernel: the gcc -O2/-O3 baseline of the table differs "
  "slightly from the main timings). Histogram small differs by 2-8% and not by one factor per kernel: three Opus 5 histogram "
  "programs (L2 rep0, L2 rep2, L3 rep2) have a median-based speed of 0.92, 0.48 and 0.70 over gcc -O2 but a minimum-based speed "
  "of 1.33, 0.97 and 0.88 (bimodal runs); the paper's 1.28 is not reproduced by the main timings. "
  "The cause of the paper's higher value is not established.\n")

P("## tab:xform and the numbers of its paragraph\n")
kernels, ref, control = X.control_times()
res = X.analyse(data, cells, three, kernels, ref, control)
px = parse_table("appendix.tex", "tab:xform")
cellsx, off = 0, []
for k in X.ORDER:
    pv = [tuple(float(x) for x in c.split("/")) for c in px[k]]
    mine = [(res["xc_o3"]["small"][k], res["xc_o3"]["large"][k])]
    for lab, _, _ in three:
        m = res["model"][lab]
        mine += [(m["o3"]["small"][k], m["o3"]["large"][k]), (m["xc"]["small"][k], m["xc"]["large"][k])]
    for i, (a, b) in enumerate(zip(mine, pv)):
        for j in range(2):
            cellsx += 1
            if abs(a[j] - b[j]) > 0.051 + 0.01 * b[j]:
                off.append((k, i, "sl"[j], a[j], b[j]))
P(f"{cellsx} entries of the table (shown to one decimal), {len(off)} differ by more than rounding (0.05 plus 1%): {off}\n")
P("| number in the text | recomputed | paper |\n|---|---|---|")
txt = []
def add(name, mine, paper, tol=0.0151):
    txt.append(check(name, mine, paper, tol))
for s, (e, lo, hi) in res["xc_o3_ci"].items():
    pe, plo, phi = {"small": (6.6, 4.5, 9.4), "large": (4.4, 3.0, 6.4)}[s]
    for nm, a, b in (("est", e, pe), ("lo", lo, plo), ("hi", hi, phi)):
        add(f"C control over gcc -O3 {s} {nm}", a, b, 0.051)
ptext = {"Claude Opus 5": {"small": (1.09, 0.95, 1.27), "large": (1.00, 0.89, 1.14)},
         "Claude Opus 5.5": {"small": (0.77, 0.65, 0.96), "large": (0.81, 0.73, 0.89)},
         "Kimi-K3": {"small": (0.70, 0.61, 0.83), "large": (0.77, 0.69, 0.85)}}
for lab, d in ptext.items():
    for s, pv in d.items():
        for nm, a, b in zip(("est", "lo", "hi"), res["model"][lab]["xc_ci"][s], pv):
            add(f"{lab} vs C control {s} {nm}", a, b)
for lab in ptext:
    f = [v for d in res["model"][lab]["fixed"].values() for v in d.values()]
    P(f"| fixed compiler range {lab} | {min(f):.2f}-{max(f):.2f} | {'1.1-1.4' if lab == 'Claude Opus 5' else '0.8-1.0 (other two)'} | - |")
for lab in ptext:
    b = [res["model"][lab]["best"][s]["geomean"] for s in t.SIZES]
    P(f"| best of 20 / control {lab} small, large | {b[0]:.2f}, {b[1]:.2f} | {'1.4' if lab == 'Claude Opus 5' else '0.9-1.1 (other two)'} | - |")
for k, pv in (("sort8", "Opus 5 1.7 / 1.6, others 0.9"), ("gesummv", "1.5-2.0 small, 1.1 large"), ("syrk", "Opus 5 1.2-1.5"), ("3mm", "Opus 5 1.2-1.5")):
    P(f"| {k} (xC small / large) | " + "; ".join(f"{lab.split()[-1]} {res['model'][lab]['xc']['small'][k]:.2f} / {res['model'][lab]['xc']['large'][k]:.2f}" for lab in ptext) + f" | {pv} | - |")
P("\nIntervals: bootstrap over the 13 kernels, 2,000 resamples, seed 0 (`desc_perf.bootstrap`). Control = fastest of the build variants of the "
  "three control sessions (median gcc -O2 of those sessions; the paper's own control sessions are not available). "
  f"{sum(not x for x in txt)} of {len(txt)} interval numbers differ by more than 0.015: see DIFFERS above.\n")

P("## tab:lib and its paragraph\n")
lib = L.lib_data()
ptab = {"Claude Opus 5": [[1.52, 1.26, 0.69, 1.08], [1.08, 1.08, 0.39, 0.77]],
        "Claude Opus 5.5": [[1.62, 1.06, 0.37, 0.84], [1.11, 1.06, 0.25, 0.66]],
        "Kimi-K3": [[1.23, 0.91, 0.39, 0.74], [1.06, 0.97, 0.24, 0.63]]}
P("| entry | recomputed | paper | |\n|---|---|---|---|")
lvl = list(L.LEVELS.values()) + [L.ALL]
for si, s in enumerate(t.SIZES):
    for j, ks in enumerate(lvl):
        check(f"OpenBLAS / gcc {s} {['BLAS-1', 'BLAS-2', 'BLAS-3', 'all'][j]}", L.level_geo({k: L.lib_speed(lib, k, s) for k in L.ALL}, ks),
              [[2.87, 7.56, 10.68, 6.55], [1.36, 3.65, 17.66, 4.74]][si][j], TOL) or None
        P(lines.pop()) if False else None
lines_before = len(lines)
for lab, run, model in three:
    r = L.ratios(data, lib, cells, run, model)
    for si, s in enumerate(t.SIZES):
        for j, ks in enumerate(lvl):
            check(f"{lab} {s} {['BLAS-1', 'BLAS-2', 'BLAS-3', 'all'][j]}", L.level_geo(r[s], ks), ptab[lab][si][j], TOL)
for lab, s, pv in (("Claude Opus 5", "small", (1.08, 0.86, 1.44)), ("Claude Opus 5", "large", (0.77, 0.59, 0.99))):
    r = L.ratios(data, lib, cells, t.CL, "claude-opus-5@thinking-on")
    for nm, a, b in zip(("est", "lo", "hi"), L.overall_ci(r[s]), pv):
        check(f"Opus 5 all {s} {nm}", a, b, TOL)
big = {s: {k: L.lib_speed(lib, k, s) for k in L.ALL} for s in t.SIZES}
for j, nm in enumerate(["BLAS-1", "BLAS-2", "BLAS-3"]):
    v = [big["large"][k] for k in L.LEVELS[nm]]
    P(f"| OpenBLAS / gcc -O2 large {nm} range | {min(v):.2f}-{max(v):.2f} | {['1.1-1.5', '2.2-6.2', '11-25'][j]} | - |")
v = [L.level_geo(L.ratios(data, lib, cells, run, m)["large"], L.LEVELS[nm]) for _, run, m in three for nm in ("BLAS-1", "BLAS-2")]
P(f"| BLAS-1/2 large, three models, range | {min(v):.2f}-{max(v):.2f} | 0.97-1.11 | - |")
for lab, run, m in three[:2]:
    r = L.ratios(data, lib, cells, run, m)["large"]
    P(f"| {lab} large atax/bicg/mvt/gemver range, gesummv | {min(r[k] for k in ('atax', 'bicg', 'mvt', 'gemver')):.2f}-{max(r[k] for k in ('atax', 'bicg', 'mvt', 'gemver')):.2f}, {r['gesummv']:.2f} | {'1.06-1.38, 0.95' if lab == 'Claude Opus 5' else '1.07-1.34'} | - |")
lowers = [x for x in t.SPEED_VARIANTS[9:]]
v = [L.level_geo(L.ratios(data, lib, cells, run, m)["small"], L.ALL) for _, run, m in lowers]
P(f"| variants from Sonnet 5.5 down in tab:speed, all kernels small, range | {min(v):.2f}-{max(v):.2f} | 0.17-0.46 | - |")
nonrm = [k for k in L.ALL if k != "nrm2"]
fn = {}
for s in t.SIZES:
    fn[s] = [(L.level_geo(L.ratios(data, lib, cells, run, m)[s], [k for k in L.LEVELS["BLAS-1"] if k != "nrm2"]),
              L.level_geo(L.ratios(data, lib, cells, run, m)[s], nonrm)) for _, run, m in three]
P(f"| footnote: BLAS-1 without nrm2 small / large | " + " ".join(f"{a:.2f}" for a, _ in fn['small']) + " / " + " ".join(f"{a:.2f}" for a, _ in fn['large']) + " | 0.99/0.96/0.84 / 0.99/0.98/0.97 | - |")
P(f"| footnote: all without nrm2 small / large | " + " ".join(f"{b:.2f}" for _, b in fn['small']) + " / " + " ".join(f"{b:.2f}" for _, b in fn['large']) + " | 0.96/0.71/0.66 / 0.74/0.62/0.59 | - |")

P("\n## tab:perkernel-lib\n")
pl = parse_table("appendix.tex", "tab:perkernel-lib")
off, n = [], 0
for k, pv in pl.items():
    pv = [float(x) for x in pv]
    mine = [lib_s for lib_s in (L.lib_speed(lib, k, s) for s in t.SIZES)]
    for _, run, m in three:
        r = L.ratios(data, lib, cells, run, m)
        mine += [r[s][k] for s in t.SIZES]
    n += len(pv)
    off += [(k, i, a, b) for i, (a, b) in enumerate(zip(mine, pv)) if abs(a - b) > TOL]
P(f"{n} cells compared, {len(off)} differ beyond rounding: {[(k, i, round(a, 2), b) for k, i, a, b in off]}\n")

P("## tab:speed (informational; not in the task list)\n")
ps = {}
for line in open(t.PAPER + "/05-results.tex").read().split("label{tab:speed}")[1].split("\\bottomrule")[0].splitlines():
    m = re.match(r"\s*(.+?) & ([\d.]+) & ([\d.]+) & (\d+) & (\d+) \\\\", line)
    if m:
        ps[m.group(1).replace("$^\\ast$", "")] = (float(m.group(2)), float(m.group(3)))
P("| variant | small recomputed | small paper | large recomputed | large paper |\n|---|---|---|---|---|")
for lab, run, m in t.SPEED_VARIANTS:
    cs = t.select(cells, run, m)
    v = [t.geomean(x / t.o3(data, k, s) for k, x in t.per_kernel(cs, s).items()) for s in t.SIZES]
    pp = ps.get(lab.replace("``no reasoning''", "(``no reasoning'')").replace("GLM-5.3-Flash (", "GLM-5.3-Flash (")) or ps.get(lab, (float("nan"),) * 2)
    P(f"| {lab} | {v[0]:.2f} | {pp[0]} | {v[1]:.2f} | {pp[1]} |")
print("\n".join(lines))
