#!/usr/bin/env python3
# LaTeX tables from viac_stats.py --json: the appendix level table (tab:levels-tost) and tab:spark with CIs
# usage: python3 scripts/viac_latex.py stats.json > tables.tex

import json
import sys

from viac_stats import LEVELS, VARIANTS

d = json.load(open(sys.argv[1]))


def p(x):
    return f"{100 * x:.0f}"


def s(x):
    v = round(100 * x)
    return f"$+{v}$" if v > 0 else ("$0$" if v == 0 else f"$-{-v}$")


def interval(lo, hi):
    return f"[{s(lo)}, {s(hi)}]"


labels = [l for _, _, l in VARIANTS]
first, rep = d["level_first"]["per_variant"], d["level_repair"]["per_variant"]
print(r"""\begin{table*}[t]
  \centering
  \caption{First-try pass rate (\%) per description level, and L3$-$L0 in points with 95\% and 90\% intervals (bootstrap
  over kernels, 2000 resamples). Equivalent: the 90\% interval lies within $\pm 10$ points (TOST at $\alpha = 0.05$).}
  \label{tab:levels-tost}
  \begin{tabular}{lrrrrrllc}
    \toprule
    model & L0 & L1 & L2 & L3 & L3$-$L0 & 95\% CI & 90\% CI & equivalent \\
    \midrule""")
for l in labels:
    r, f = d["level_rates"][l], first[l]
    eq = -0.10 < f["lo90"] and f["hi90"] < 0.10
    print(f"    {l.replace('(no reasoning)', '(no reasoning)')} & " + " & ".join(p(r[lv][0]) for lv in LEVELS)
          + f" & {s(f['diff'])} & {interval(f['lo95'], f['hi95'])} & {interval(f['lo90'], f['hi90'])} & {'yes' if eq else 'no'} \\\\")
m = d["level_first"]["macro"]
mean = {lv: sum(d["level_rates"][l][lv][0] for l in labels) / len(labels) for lv in LEVELS}
print(r"    \midrule")
print(f"    mean of {len(labels)} variants & " + " & ".join(p(mean[lv]) for lv in LEVELS)
      + f" & {s(m[0])} & {interval(m[1], m[2])} & {interval(m[3], m[4])} & \\\\")
print(r"""    \bottomrule
  \end{tabular}
\end{table*}
""")

print(r"""\begin{table}[t]
  \centering
  \caption{Pass rate (\%) on the nine application kernels and four library-grade kernels, and difference to the 24 textbook
  kernels (points, same variant; 95\% CI, bootstrap over the kernels of both sets).}
  \label{tab:spark}
  \setlength{\tabcolsep}{3pt}
  \begin{tabular}{lrrll}
    \toprule
    & \multicolumn{2}{c}{pass (\%)} & \multicolumn{2}{c}{$-$ textbook} \\
    model & first & repair & first & repair \\
    \midrule""")
for run, name in (("desc_spark", "application kernels"), ("desc_lib", "library-grade kernels")):
    print(f"    \\multicolumn{{5}}{{l}}{{\\emph{{{name}}}}} \\\\")
    rows = sorted(d[run]["per_variant"].items(), key=lambda kv: -kv[1]["first"])
    for l, r in rows:
        f, rp = r["d_first"], r["d_repair"]
        print(f"    {l} & {p(r['first'])} & {p(r['repair'])} & {s(f[0])} {interval(f[1], f[2])} & {s(rp[0])} {interval(rp[1], rp[2])} \\\\")
    mf, mr = d[run]["macro"]
    print(f"    mean of variants & & & {s(mf[0])} {interval(mf[1], mf[2])} & {s(mr[0])} {interval(mr[1], mr[2])} \\\\")
    print(r"    \midrule" if run == "desc_spark" else r"    \bottomrule")
print(r"""  \end{tabular}
\end{table}""")
