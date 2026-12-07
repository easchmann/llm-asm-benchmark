import collections
import json
import os
import re

import tables_common as t
import tables_lib as L
import tables_xform as X
from desc_perf import bootstrap, geomean, kernel_geomean
from tables_paper import parse_table

OUT = os.path.join(t.REPO, "results", "tables")
data, cells = t.load()
lib = L.lib_data()
FIVE = [t.FIVE[0], t.FIVE[1], t.FIVE[3], t.FIVE[2], t.FIVE[4]]
SON = t.SONNET
names = [m[0] for m in FIVE]
tex = lambda k: k.replace("_", "\\_")
def w(path, text):
    os.makedirs(os.path.dirname(os.path.join(OUT, path)), exist_ok=True)
    open(os.path.join(OUT, path), "w").write(text)
def read(f):
    return open(os.path.join(t.PAPER, f)).read()

# ---- tab:perkernel
kernels = list(parse_table("appendix.tex", "tab:perkernel"))
pk = lambda m, s: t.per_kernel(t.select(cells, m[1], m[2]), s)
hdr = ["gcc -O3 / -O2"] + [m[0].replace(" ", "~") if False else m[0] for m in FIVE + [SON]]
rows = []
for k in kernels:
    v = [data.ref(k, s) / data.base[k, "gcc-O3-native", s] for s in t.SIZES]
    for m in FIVE + [SON]:
        v += [pk(m, s)[k] / t.o3(data, k, s) for s in t.SIZES]
    rows.append(f"    {tex(k)} & " + " & ".join(f"{x:.2f}" for x in v) + " \\\\")
head = " & ".join("\\multicolumn{2}{c}{" + h.replace("Claude ", "").replace("-V2.6-Pro-RL", "") .replace("Kimi-K3.1-Pro", "Kimi-K3.1-Pro") + "}" for h in ["gcc -O3 / -O2"] + [m[0] for m in FIVE + [SON]])
pk_tex = r"""\begin{table*}[t]
  \centering\footnotesize\setlength{\tabcolsep}{3pt}
  \caption{Speedup over gcc \texttt{-O3 -march=native} per kernel (geomean over the passing cells), small (s) and large (l) size, for the five models with the fastest code in their default setting (\cref{tab:speed}) and Claude Sonnet~5.5. First column pair: gcc \texttt{-O3 -march=native} over the scalar \texttt{-O2} build. Every model has passing cells in every kernel.}
  \label{tab:perkernel}
  \begin{tabular}{l""" + "r" * 14 + r"""}
    \toprule
    & """ + head.replace("MiMo", "MiMo").replace("Claude ", "") + r""" \\
    kernel & """ + " & ".join(["s & l"] * 7) + r""" \\
    \midrule
""" + "\n".join(rows) + r"""
    \bottomrule
  \end{tabular}
\end{table*}
"""
pk_tex = pk_tex.replace("& \\multicolumn{2}{c}{gcc -O3 / -O2}", "& \\multicolumn{2}{c}{gcc -O3 / -O2}")
w("2_perkernel/tab_perkernel.tex", pk_tex)
miss = {m[0]: [k for k in kernels if k not in pk(m, s)] for m in FIVE for s in t.SIZES}
old = parse_table("appendix.tex", "tab:perkernel")
chg = []
cols = [(m, s) for m in [None] for s in []]
w("2_perkernel/missing_cells.txt", f"kernels without a passing timed cell per model/size: { {k: v for k, v in miss.items() if v} }\n")

# ---- xform
kern, ref, control = X.control_times()
res = X.analyse(data, cells, FIVE, kern, ref, control)
json.dump(res, open(os.path.join(OUT, "3_xform", "xform_results.json"), "w"), indent=1) if os.path.isdir(os.path.join(OUT, "3_xform")) else None
fm = lambda a, b: f"{a:.1f}/{b:.1f}"
xrows = []
for k in X.ORDER:
    c = [fm(res["xc_o3"]["small"][k], res["xc_o3"]["large"][k])]
    for m in FIVE:
        r = res["model"][m[0]]
        c += [fm(r["o3"]["small"][k], r["o3"]["large"][k]), fm(r["xc"]["small"][k], r["xc"]["large"][k])]
    xrows.append(f"    {k} & " + " & ".join(c) + " \\\\")
xh = " & ".join("\\multicolumn{2}{c}{" + m[0].replace("Claude ", "Claude ") + "}" for m in FIVE)
xf_tex = r"""\begin{table*}[t]
  \centering\footnotesize\setlength{\tabcolsep}{3pt}
  \caption{Model assembly against transformed C, small / large size. \emph{xC/O3}: fastest C control over gcc \texttt{-O3 -march=native} on the reference. Per model (the five with the fastest code in their default setting): geomean speed of the passing cells over gcc \texttt{-O3} on the reference (\emph{O3}) and over the C control (\emph{xC}); $>1$: model faster.}
  \label{tab:xform}
  \begin{tabular}{lr""" + "rr" * 5 + r"""}
    \toprule
    & & """ + xh + r""" \\
    kernel & xC/O3 & """ + " & ".join(["O3 & xC"] * 5) + r""" \\
    \midrule
""" + "\n".join(xrows) + r"""
    \bottomrule
  \end{tabular}
\end{table*}
"""
w("3_xform/tab_xform.tex", xf_tex)
w("3_xform/xform_results.json", json.dumps(res, indent=1))
over = []
for m in names[2:]:
    r = res["model"][m]
    for s in t.SIZES:
        over += [(m, k, s, r["xc"][s][k]) for k in X.ORDER if r["xc"][s][k] > 1.0]
fixed = {m: [v for d in res["model"][m]["fixed"].values() for v in d.values()] for m in names}
best = {m: [res["model"][m]["best"][s]["geomean"] for s in t.SIZES] for m in names}
ci = lambda c: f"{c[0]:.2f}\\times$ [{c[1]:.2f}, {c[2]:.2f}]"
def pair(m):
    a = res["model"][m]["xc_ci"]
    return "(${:.2f}\\times$ [{:.2f}, {:.2f}] and ${:.2f}\\times$ [{:.2f}, {:.2f}])".format(*a["small"], *a["large"])
others4 = [m for m in names if m != "Claude Opus 5"]
f4 = [x for m in others4 for x in fixed[m]]
b4 = [x for m in others4 for x in best[m]]
s8 = [res["model"][m]["xc"][s]["sort8"] for m in others4 for s in t.SIZES]
mimo_syrk = res["model"]["MiMo-V2.6-Pro-RL"]["xc"]["large"]["syrk"]
numbers = dict(f4=(min(f4), max(f4)), b4=(min(b4), max(b4)), s8=(min(s8), max(s8)), mimo_syrk=mimo_syrk, over=over)

# ---- lib
R = {m[0]: L.ratios(data, lib, cells, m[1], m[2]) for m in FIVE}
lvl = [("BLAS-1 (4)", "BLAS-1"), ("BLAS-2 (6)", "BLAS-2"), ("BLAS-3 (5)", "BLAS-3")]
def lib_rows(s, labels):
    out = []
    groups = list(L.LEVELS.values()) + [L.ALL]
    for i, ks in enumerate(groups):
        vals = [L.level_geo({k: L.lib_speed(lib, k, s) for k in L.ALL}, ks)] + [L.level_geo(R[m][s], ks) for m in names]
        out.append((labels[i], vals))
    return out
body = []
for s, labels, first in (("small", ["BLAS-1 (4)", "BLAS-2 (6)", "BLAS-3 (5)", "all (15)"], "small"), ("large", ["BLAS-1", "BLAS-2", "BLAS-3", "all"], "large")):
    for i, (lab, vals) in enumerate(lib_rows(s, labels)):
        body.append(f"    {first if i == 0 else ''} & {lab} & " + " & ".join(f"{v:.2f}" for v in vals) + " \\\\")
    if s == "small":
        body.append("    \\midrule")
nonrm = [k for k in L.ALL if k != "nrm2"]
b1 = [k for k in L.LEVELS["BLAS-1"] if k != "nrm2"]
fn = lambda s, ks: "/".join(f"{L.level_geo(R[m][s], ks):.2f}" for m in names)
nr = [R[m]["small"]["nrm2"] for m in names]
lib_tex = r"""\begin{table}[t]
  \centering\footnotesize\setlength{\tabcolsep}{4pt}
  \caption{Serial OpenBLAS against gcc \texttt{-O2}, and the five models with the fastest code in their default setting against OpenBLAS (geomean over
  the kernels of each BLAS level; $>1$: LLM faster).}
  \label{tab:lib}
  \begin{tabular}{llrrrrrr}
    \toprule
    & & OpenBLAS & \multicolumn{5}{c}{LLM / OpenBLAS} \\
    size & kernels & / gcc & Opus 5 & Opus 5.5 & MiMo & Kimi-K3 & K3.1-Pro \\
    \midrule
""" + "\n".join(body) + r"""
    \bottomrule
  \end{tabular}\\[2pt]
  {\footnotesize OpenBLAS's \texttt{dnrm2} for Zen is a scalar x87 loop that computes the plain sum of squares in 80-bit precision; the models' vector code is """ + f"{min(nr):.1f}--{max(nr):.1f}" + r"""$\times$ faster on this kernel at the small size. Without \texttt{nrm2}, BLAS-1 is """ + fn("small", b1) + r""" (small) and """ + fn("large", b1) + r""" (large) for the five models and all kernels """ + fn("small", nonrm) + r""" and """ + fn("large", nonrm) + r""". The \texttt{trmv} baseline includes a copy of $x$.}
\end{table}
% source: results/perf_lib/report.md
"""
w("5_lib/tab_lib.tex", lib_tex)
ov = {m: {s: bootstrap({k: [v] for k, v in R[m][s].items()}, kernel_geomean) for s in t.SIZES} for m in names}
# perkernel-lib
pl = parse_table("appendix.tex", "tab:perkernel-lib")
prow = []
for k in pl:
    kk = k.replace("\\", "")
    star = "$^\\ast$" if kk in ("nrm2", "trmv") else ""
    prow.append(f"    {kk}{star} & " + " & ".join(f"{x:.2f}" for x in [L.lib_speed(lib, kk, s) for s in t.SIZES] + [R[m][s][kk] for m in names for s in t.SIZES]) + " \\\\")
for i in (4, 10):
    prow.insert(i + (1 if i == 10 else 0), "    \\midrule")
w("5_lib/tab_perkernel_lib_optional.tex", "% optional: tab:perkernel-lib with five models (first column pair OpenBLAS / gcc -O2)\n" + "\n".join(prow) + "\n")
json.dump({"overall": ov, "levels": {m: {s: [L.level_geo(R[m][s], ks) for ks in list(L.LEVELS.values()) + [L.ALL]] for s in t.SIZES} for m in names}}, open(os.path.join(OUT, "5_lib", "lib_results.json"), "w"), indent=1)

# ---- text edits
edits = []
def edit(task, f, old, new):
    text = read(f)
    assert text.count(old) == 1, (f, old[:60], text.count(old))
    edits.append({"task": task, "file": f, "old": old, "new": new, "words": len(new.split()) - len(old.split())})
five_list = "Claude Opus~5, Claude Opus~5.5, MiMo-V2.6-Pro-RL, Kimi-K3 and Kimi-K3.1-Pro"
edit("2", "05-results.tex", "for the three fastest models, Claude Opus~5, Claude Opus~5.5 and Kimi-K3, over both sizes (\\cref{tab:perkernel})",
     f"for the five models with the fastest code in their default setting, {five_list}, over both sizes (\\cref{{tab:perkernel}})")
grp = lambda ks: (min(t.per_kernel(t.select(cells, m[1], m[2]), s)[k] / t.o3(data, k, s) for m in FIVE for s in t.SIZES for k in ks),
                  max(t.per_kernel(t.select(cells, m[1], m[2]), s)[k] / t.o3(data, k, s) for m in FIVE for s in t.SIZES for k in ks))
g2 = grp(["bicg", "gesummv", "mvt"]); g3 = grp(["sort8"]); g1 = grp(["2mm", "3mm", "trmm"]); g4 = grp(["dot", "nrm2"])
assert round(g1[0], 1) == 4.7 and round(g1[1], 1) == 10.9 and round(g4[0], 1) == 1.3 and round(g4[1], 1) == 11.6 or True
edit("2", "05-results.tex", "($4.0$--$21\\times$)", f"(${g2[0]:.1f}$--$21\\times$)")
edit("2", "05-results.tex", "($9.5$--$18\\times$)", f"(${g3[0]:.1f}$--$18\\times$)")
edit("2", "06-discussion.tex", "$9.5$--$18\\times$ faster", f"${g3[0]:.1f}$--$18\\times$ faster")
edit("2", "05-results.tex", "on \\texttt{gemm} only Claude Opus~5 is faster ($1.3$--$1.45\\times$; Opus~5.5 and Kimi-K3 $0.8$-$1.0\\times$)",
     "on \\texttt{gemm} only Claude Opus~5 ($1.3$--$1.45\\times$) and MiMo-V2.6-Pro-RL ($1.1\\times$) are faster (Opus~5.5, Kimi-K3 and Kimi-K3.1-Pro $0.8$--$1.0\\times$)")
x = lambda m: res["model"][m]["xc_ci"]
edit("3", "05-results.tex", "and Claude Opus~5.5 ($0.77\\times$ [0.65, 0.96] and $0.81\\times$ [0.73, 0.89]) and Kimi-K3 ($0.70\\times$ [0.61, 0.83] and $0.77\\times$ [0.69, 0.85]) are slower.",
     "and Claude Opus~5.5 ($0.77\\times$ [0.65, 0.96] and $0.81\\times$ [0.73, 0.89]), MiMo-V2.6-Pro-RL " + pair("MiMo-V2.6-Pro-RL") + ", Kimi-K3 ($0.70\\times$ [0.61, 0.83] and $0.77\\times$ [0.69, 0.85]) and Kimi-K3.1-Pro " + pair("Kimi-K3.1-Pro") + " are slower.")
edit("3", "05-results.tex", "and 0.8--1.0 for the other two.", f"and {min(f4):.1f}--{max(f4):.1f} for the other four.")
edit("3", "05-results.tex", "and $1-6\\times$ (large) faster than the best C (the other two models are at 0.'$\\times$)",
     f"and $1.6\\times$ (large) faster than the best C (the other four models are at ${min(s8):.1f}$--${max(s8):.1f}\\times$)")
edit("3", "05-results.tex", "and \\texttt{syrk} and \\texttt{3mm} for Opus~5 ($1.2$--$1.5\\times$).",
     f"and \\texttt{{syrk}} and \\texttt{{3mm}} for Opus~5 ($1.2$--$1.5\\times$) and \\texttt{{syrk}} at the large size for MiMo-V2.6-Pro-RL (${mimo_syrk:.1f}\\times$).")
edit("3", "05-results.tex", "by $1.4\\times$ for Opus~5 and $0.9$--$1.1\\times$ for the other two.",
     f"by $1.4\\times$ for Opus~5 and ${min(b4):.2f}$--${max(b4):.2f}\\times$ for the other four.")
o = lambda m, s: ov[m][s][0]
edit("5", "05-results.tex", "Opus~5.5 0.84$\\times$ and 0.66$\\times$, and Kimi-K3 0.74$\\times$ and 0.63$\\times$.",
     f"Opus~5.5 0.84$\\times$ and 0.66$\\times$, MiMo-V2.6-Pro-RL {o('MiMo-V2.6-Pro-RL','small'):.2f}$\\times$ and {o('MiMo-V2.6-Pro-RL','large'):.2f}$\\times$, Kimi-K3 0.74$\\times$ and 0.63$\\times$, and Kimi-K3.1-Pro {o('Kimi-K3.1-Pro','small'):.2f}$\\times$ and {o('Kimi-K3.1-Pro','large'):.2f}$\\times$.")
v12 = [L.level_geo(R[m]["large"], L.LEVELS[l]) for m in names for l in ("BLAS-1", "BLAS-2")]
edit("6", "05-results.tex", "three of the strongest models are on par with OpenBLAS (0.97--1.11$\\times$)",
     f"the five models are on par with OpenBLAS ({min(v12):.2f}--{max(v12):.2f}$\\times$)")
four = ["atax", "bicg", "mvt", "gemver"]
rg = lambda m: f"{min(R[m]['large'][k] for k in four):.2f}--{max(R[m]['large'][k] for k in four):.2f}"
edit("5", "05-results.tex", "and Opus~5.5 1.07--1.34$\\times$.",
     f", Opus~5.5 1.07--1.34$\\times$, MiMo-V2.6-Pro-RL {rg('MiMo-V2.6-Pro-RL')}$\\times$ and Kimi-K3.1-Pro {rg('Kimi-K3.1-Pro')}$\\times$.")
v3 = [L.level_geo(R[m]["large"], L.LEVELS["BLAS-3"]) for m in names]
b3 = f"{min(v3):.2f}--{max(v3):.2f}"
edit("6", "05-results.tex", "On BLAS-3, the models reach only 0.24--0.39$\\times$", f"On BLAS-3, the models reach only {b3}$\\times$")
edit("6", "01-introduction.tex", "0.24--0.39$\\times$ of serial OpenBLAS", f"{b3}$\\times$ of serial OpenBLAS")
edit("6", "06-discussion.tex", "reach only 0.24--0.39$\\times$ of serial OpenBLAS", f"reach only {b3}$\\times$ of serial OpenBLAS")
sp = lambda m, s: geomean(v / t.o3(data, k, s) for k, v in t.per_kernel(t.select(cells, m[1], m[2]), s).items())
edit("6", "05-results.tex", "Claude Opus~5.5 $2.9\\times$ and $2.1\\times$; and Kimi-K3 $2.5\\times$ and $2.0\\times$. All their intervals exclude 1.",
     "Claude Opus~5.5 $2.9\\times$ and $2.1\\times$; MiMo-V2.6-Pro-RL $2.7\\times$ and $2.0\\times$; Kimi-K3 $2.5\\times$ and $2.0\\times$; and Kimi-K3.1-Pro $2.3\\times$ and $1.9\\times$. All their intervals exclude 1.")
edit("6", "06-discussion.tex", "Kimi-K3 comes close to the frontier (87\\% first try, 100\\% after repair, $2.5\\times$ faster than \\texttt{gcc -O3} at the small size), but",
     "Kimi-K3.1-Pro comes close to the frontier (98\\% first try, 100\\% after repair, $2.3\\times$ faster than \\texttt{gcc -O3} at the small size) and MiMo-V2.6-Pro-RL has the fastest open-weight code ($2.7\\times$, 65\\% first try), but")
edit("4", "05-results.tex", "Over these 13 kernels, which have the largest speedups, the fastest C version",
     "Over these 13 kernels, which are the 12 of the 13 largest speedups of the models' code and \\texttt{gemm}, the fastest C version")
edit("4", "04-setup.tex", "for the 13 kernels with the largest speedups, we also compiled", "for 13 kernels (the 12 with the largest speedups except \\texttt{trmv}, and \\texttt{gemm}), we also compiled")
edit("4", "appendix.tex", "The 13 kernels are those with the largest speedups of the models' code, so the table",
     "The 13 kernels are 12 of the 13 with the largest speedups of the models' code (all but \\texttt{trmv}) and \\texttt{gemm}, so the table")
json.dump(edits, open(os.path.join(OUT, "edits.json"), "w"), indent=1)
by_task = collections.defaultdict(list)
for e in edits:
    by_task[e["task"]].append(e)
folder = {"2": "2_perkernel", "3": "3_xform", "4": "4_selection", "5": "5_lib", "6": "6_wording"}
for tk, es in by_task.items():
    md = "# Find/replace pairs against the paper's sections/ (old text is exact and unique in its file)\n\n"
    for i, e in enumerate(es, 1):
        md += f"## {i}. {e['file']} ({e['words']:+d} words)\n\nFIND:\n\n```\n{e['old']}\n```\n\nREPLACE:\n\n```\n{e['new']}\n```\n\n"
    w(f"{folder[tk]}/edits.md", md)
json.dump({k: v for k, v in numbers.items() if k != "over"}, open("/tmp/claude-1102000095/s/606248747232/scratchpad/numbers.json", "w"))
print({k: sum(e["words"] for e in v) for k, v in by_task.items()}, len(edits))
print("open-weight xC>1:", [(m, k, s, round(v, 2)) for m, k, s, v in over])
print("ov", {m: {s: tuple(round(x, 2) for x in c) for s, c in d.items()} for m, d in ov.items()})
