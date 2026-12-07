import collections
import json
import os

import tables_common as t
from desc_perf import bootstrap, geomean

OUT = os.path.join(t.REPO, "results", "tables", "matched")
data, cells = t.load()
ref = {(c["kernel"], c["level"], c["repeat"]): c for c in t.select(cells, t.CL, "claude-opus-5@thinking-on")}
ps = {}
rows = []
for lab, run, m in t.SPEED_VARIANTS[1:]:
    cs = [c for c in t.select(cells, run, m) if c["passed"] and c["hash"]]
    row = {"variant": lab, "passed": len(cs)}
    for s in t.SIZES:
        pairs = collections.defaultdict(list)
        timed = [c for c in cs if c[s]]
        miss_ref = 0
        for c in timed:
            r = ref.get((c["kernel"], c["level"], c["repeat"]))
            if not r or not r[s]:
                miss_ref += 1
                continue
            o = t.o3(data, c["kernel"], s)
            pairs[c["kernel"]].append((c[s] / o, r[s] / o))
        n = sum(map(len, pairs.values()))
        stat = lambda i: (lambda bk: geomean(geomean(p[i] for p in v) for v in bk.values() if v))
        own_all = geomean(geomean(c[s] / t.o3(data, k, s) for c in timed if c["kernel"] == k) for k in {c["kernel"] for c in timed})
        d = {"cells": n, "kernels": len(pairs), "out": len(cs) - n, "out_opus": miss_ref, "own": stat(0)(pairs), "opus": stat(1)(pairs), "unmatched": own_all}
        if len(pairs) >= 5:
            d["ratio"] = bootstrap(pairs, lambda bk: stat(0)(bk) / stat(1)(bk))
        row[s] = d
    rows.append(row)
json.dump(rows, open(os.path.join(OUT, "matched.json"), "w"), indent=1)
ci = lambda d: f"{d['ratio'][0]:.2f} [{d['ratio'][1]:.2f}, {d['ratio'][2]:.2f}]" if "ratio" in d else "--"
body = []
for r in rows:
    cols = []
    for s in t.SIZES:
        d = r[s]
        cols += [f"{d['cells']}/{d['kernels']}/{d['out']}", f"{d['own']:.2f}", f"{d['opus']:.2f}", ci(d), f"{d['unmatched']:.2f}"]
    body.append("    " + r["variant"].replace("``no reasoning''", "(``no reasoning'')").replace("GLM-5.3-Flash ((", "GLM-5.3-Flash (") + " & " + " & ".join(cols) + " \\\\")
tex = r"""\begin{table*}[t]
  \centering\footnotesize\setlength{\tabcolsep}{3pt}
  \caption{Speed of each variant of \cref{tab:speed} against Claude Opus~5 (thinking) on the same cells. For every variant, the columns \emph{variant} and \emph{Opus 5} are the geomean speedup over gcc \texttt{-O3 -march=native} of the variant and of Opus~5 on exactly the cells the variant passes (kernel, level, repeat; mean of log speedups within a kernel, then geomean over kernels). The Opus~5 column is therefore a different subset in each row, not Opus~5's overall speed (3.54$\times$ small, 2.41$\times$ large). \emph{Ratio}: variant / Opus~5 with a paired 95\% bootstrap interval over kernels (2{,}000 resamples; none for fewer than 5 kernels). \emph{n/k/out}: cells and kernels compared, and passing cells left out (the variant's cell has no timed program at that size, e.g.\ it crashes at the large size, or Opus~5 has none; the latter never happens). \emph{tab:speed}: the variant's speedup over all its cells, as in \cref{tab:speed}. The comparison is conditional on success: it says nothing about cells a variant fails and is not a corrected ranking.}
  \label{tab:matched}
  \begin{tabular}{l""" + "rrrrr" * 2 + r"""rr}
    \toprule
    & \multicolumn{5}{c}{small} & \multicolumn{5}{c}{large} \\
    variant & n/k/out & variant & Opus 5 & ratio & tab:speed & n/k/out & variant & Opus 5 & ratio & tab:speed \\
    \midrule
""".replace("rr}\n", "}\n").replace("rrrrrrrrrrrr}", "rrrrrrrrrr}") + "\n".join(body) + r"""
    \bottomrule
  \end{tabular}
\end{table*}
"""
open(os.path.join(OUT, "tab_matched.tex"), "w").write(tex)
def order(key, s):
    return [r["variant"] for r in sorted(rows, key=lambda r: -key(r[s]))]
for s in t.SIZES:
    a = order(lambda d: d["own"], s); b = order(lambda d: d["own"] / d["opus"], s)
    moved = [(v, a.index(v) + 1, b.index(v) + 1) for v in a if a.index(v) != b.index(v)]
    print(s, "rank changes by ratio vs own geomean:", moved)
    print(s, "Opus5 matched range", min(r[s]["opus"] for r in rows), max(r[s]["opus"] for r in rows),
          "ratio range", min(r[s]["own"] / r[s]["opus"] for r in rows), max(r[s]["own"] / r[s]["opus"] for r in rows))
    big = max(rows, key=lambda r: abs(r[s]["opus"] / (3.54 if s == "small" else 2.41) - 1)); print("  largest Opus shift", big["variant"], big[s]["opus"])
    print("  total left out", sum(r[s]["out"] for r in rows), "of which Opus5-missing", sum(r[s]["out_opus"] for r in rows))
print(body[0]); print(tex.split("\\midrule")[0][-400:])
