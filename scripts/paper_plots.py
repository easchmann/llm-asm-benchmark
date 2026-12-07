#!/usr/bin/env python3
# pgfplots figures for the paper: python3 scripts/paper_plots.py [--out results/paper_plots]
# 21 variants; pass rates are the strict endpoint over all requested cells (cells.jsonl);
# speed from the textbook report without the time limit
# inputs: FREEZE_DIR (frozen run records), STRICT_CELLS (strict endpoint per cell), PERF_REPORT (textbook speed report)
# each <out>/fig_*.tex goes into its figure environment with \input; colours and fill styles from pinkteal.sty (seaborn colorblind and mako), bar styles from figures/preamble.tex

import argparse
import collections
import csv
import math
import os
import re

from desc_analysis import bootstrap, rate, short
from desc_repair import trajectories
from gen_desc import ROOT, load_records

PERF = os.environ.get("PERF_REPORT", os.path.join(ROOT, "results", "perf_unlimited", "report_textbook.md"))  # textbook speed, no time limit
RESULTS = os.path.join(os.environ.get("FREEZE_DIR", os.path.join(ROOT, "freeze")), "results")  # frozen run records
STRICT = os.environ.get("STRICT_CELLS", os.path.join(ROOT, "results", "strict", "cells.jsonl"))  # strict endpoint per requested cell
FAILURES = os.path.join(ROOT, "results", "error_analysis", "failures.csv")
VARIANTS = [
    ("desc_claude", "claude-opus-5@thinking-on", "Claude Opus 5"),
    ("desc_claude", "claude-opus-5-5@thinking-on", "Claude Opus 5.5"),
    ("desc_claude", "claude-sonnet-5-5@thinking-on", "Claude Sonnet 5.5"),
    ("desc_claude", "claude-haiku-5-5@thinking-on", "Claude Haiku 5.5"),
    ("desc_claude", "claude-sonnet-5@thinking-on", "Claude Sonnet 5"),
    ("desc_full", "moonshotai/Kimi-K3", "Kimi-K3"),
    ("desc_claude", "claude-opus-5@thinking-off", "Claude Opus 5 (no thinking)"),
    ("desc_claude", "claude-sonnet-5@thinking-off", "Claude Sonnet 5 (no thinking)"),
    ("desc_thinking", "deepseek-ai/DeepSeek-V4-Flash@reasoning-medium", "DeepSeek-V4-Flash (reasoning)"),
    ("desc_claude", "claude-haiku-4-5-20251001@thinking-on", "Claude Haiku 4.5"),
    ("desc_full", "zai-org/GLM-5.3-Flash", "GLM-5.3-Flash"),
    ("desc_thinking", "zai-org/GLM-5.3-Flash@reasoning-none", "GLM-5.3-Flash (``no reasoning'')"),
    ("desc_claude", "claude-haiku-4-5-20251001@thinking-off", "Claude Haiku 4.5 (no thinking)"),
    ("desc_full", "deepseek-ai/DeepSeek-V4-Flash", "DeepSeek-V4-Flash"),
    ("desc_full", "Qwen/Qwen3.8-27B@reasoning-none", "Qwen3.8-27B"),
    ("desc_thinking", "Qwen/Qwen3.8-27B@reasoning-low", "Qwen3.8-27B (reasoning)"),
    ("desc_full", "moonshotai/Kimi-K3.1-Pro", "Kimi-K3.1-Pro"),
    ("desc_full", "XiaomiMiMo/MiMo-V2.6-Pro-RL", "MiMo-V2.6-Pro-RL"),
    ("desc_full", "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B", "Nemotron-3-Ultra"),
    ("desc_thinking", "XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none", "MiMo-V2.6-Pro-RL (no reasoning)"),
    ("desc_thinking", "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none", "Nemotron-3-Ultra (no reasoning)"),
]
PAIRS = [("Claude Opus 5 (no thinking)", "Claude Opus 5"), ("Claude Sonnet 5 (no thinking)", "Claude Sonnet 5"),
         ("Claude Haiku 4.5 (no thinking)", "Claude Haiku 4.5"), ("DeepSeek-V4-Flash", "DeepSeek-V4-Flash (reasoning)"),
         ("Qwen3.8-27B", "Qwen3.8-27B (reasoning)"),
         ("MiMo-V2.6-Pro-RL (no reasoning)", "MiMo-V2.6-Pro-RL"), ("Nemotron-3-Ultra (no reasoning)", "Nemotron-3-Ultra")]
SHORT = {"Claude Opus 5": ("Opus 5", "south east"), "Claude Opus 5.5": ("Opus 5.5", "east"),
         "Claude Sonnet 5.5": ("Sonnet 5.5", "south east"), "Claude Haiku 5.5": ("Haiku 5.5", "north east"),
         "Claude Sonnet 5": ("Sonnet 5", "north east"), "Kimi-K3": ("Kimi-K3", "north"),
         "Claude Opus 5 (no thinking)": ("Opus 5 off", "east"), "Claude Sonnet 5 (no thinking)": ("Sonnet 5 off", "south"),
         "DeepSeek-V4-Flash (reasoning)": ("DeepSeek r.", "north west"), "Claude Haiku 4.5": ("Haiku 4.5", "north"),
         "GLM-5.3-Flash": ("GLM", "west"), "GLM-5.3-Flash (``no reasoning'')": ("GLM ``no r.''", "east"),
         "Claude Haiku 4.5 (no thinking)": ("Haiku 4.5 off", "north west"), "DeepSeek-V4-Flash": ("DeepSeek", "south"),
         "Qwen3.8-27B": ("Qwen", "north"), "Qwen3.8-27B (reasoning)": ("Qwen r.", "south west"),
         "Kimi-K3.1-Pro": ("Kimi-K3.1", "south"), "MiMo-V2.6-Pro-RL": ("MiMo", "north west"),
         "Nemotron-3-Ultra": ("Nemotron", "north"), "MiMo-V2.6-Pro-RL (no reasoning)": ("MiMo off", "south"),
         "Nemotron-3-Ultra (no reasoning)": ("Nemotron off", "north east")}
REPAIR = ["GLM-5.3-Flash", "Claude Haiku 4.5", "DeepSeek-V4-Flash (reasoning)", "Claude Sonnet 5 (no thinking)",
          "Kimi-K3", "Claude Opus 5", "DeepSeek-V4-Flash", "Qwen3.8-27B"]
KERNELS = ["axpy", "dot", "nrm2", "scal", "atax", "bicg", "gemver", "gesummv", "mvt", "trmv", "gemm", "2mm", "3mm",
           "syrk", "trmm", "jacobi1d", "jacobi2d", "heat3d", "prefix_sum", "histogram", "popcount", "spmv",
           "lower_bound", "sort8"]
CATEGORIES = [("A", "assembler", "fcatA"), ("B", "link", "fcatB"), ("C", "ABI", "fcatC"),
              ("D", "semantics", "fcatD"), ("E", "tails", "fcatE"), ("F", "algorithm", "fcatF"),
              ("G", "crash", "fcatG"), ("X", "no code", "fcatX")]
STYLE = (r"axis lines*=left, axis line style={rkGrey}, tick style={rkGrey}, grid style={rkGrey!15, line width=0.4pt},"
         r" tick label style={font=\scriptsize, text=rkGrey}, label style={font=\footnotesize, text=rkGrey},"
         r" title style={font=\footnotesize}, legend style={draw=none, fill=none, font=\scriptsize, text=rkGrey},"
         r" legend cell align=left")


def load():
    runs = {run: trajectories(load_records(os.path.join(RESULTS, run))) for run, _, _ in VARIANTS}
    return {label: [c for c in runs[run].values() if c[0]["model"] == model] for run, model, label in VARIANTS}


def load_strict():
    """label -> list of (kernel, first, final): strict pass of every requested textbook cell."""
    labels = {(run, model): label for run, model, label in VARIANTS}
    out = collections.defaultdict(list)
    import json
    for line in open(STRICT):
        r = json.loads(line)
        if r["kset"] == "textbook" and (r["run"], r["model"]) in labels:
            ok = bool(r.get("strict_ok"))
            out[labels[(r["run"], r["model"])]].append((r["kernel"], ok and bool(r["first"]), ok and bool(r["final"])))
    return {label: out[label] for _, _, label in VARIANTS}


def srate(cells, final):
    return sum(c[2 if final else 1] for c in cells) / len(cells)


def sboot(cells, final, n=2000, seed=0):
    """95% interval of the strict rate, bootstrap over kernels (as desc_analysis.bootstrap)."""
    import random
    by = collections.defaultdict(list)
    for c in cells:
        by[c[0]].append(c)
    ks, rng, vals = sorted(by), random.Random(seed), []
    for _ in range(n):
        vals.append(srate([c for k in (rng.choice(ks) for _ in ks) for c in by[k]], final))
    vals.sort()
    return vals[int(0.025 * (n - 1))], vals[int(0.975 * (n - 1))]


def speeds(size):
    section = open(PERF).read().split("## LLM asm vs other code")[1].split("\n## ")[0]
    out = {}
    for line in section.splitlines():
        cols = [c.strip() for c in line.strip("|").split("|")]
        m = len(cols) > 4 and cols[1] == size and re.match(r"([\d.]+)x \[([\d.]+), ([\d.]+)\]", cols[4])
        if m:
            out[cols[0]] = tuple(map(float, m.groups()))
    return {label: out[f"{short(model)} ({run})"] for run, model, label in VARIANTS}


def tokens(r):
    u = r.get("usage") or {}
    return (u.get("prompt_tokens") or 0) + (u.get("completion_tokens") or 0)


def ticks(labels):
    return ",".join("{%s}" % l for l in labels)


def coords(points):
    return " ".join("(%g,%g)" % p for p in points)


def axis(options, body):
    return "\\begin{tikzpicture}\n\\begin{axis}[%s,\n  %s]\n%s\n\\end{axis}\n\\end{tikzpicture}\n" % (
        STYLE, options, "\n".join(body))


def colour(label):
    return "grpClaude" if label.startswith("Claude") else "grpOpen"


def fig_pass(cells):
    rows = sorted(((srate(c, False), srate(c, True), l) for l, c in cells.items()), reverse=True)
    n = len(rows)
    body = []
    for col in ("grpClaude", "grpOpen"):
        sel = [(n - 1 - i, f, r) for i, (f, r, l) in enumerate(rows) if colour(l) == col]
        body.append("\\addplot[repaired=%s, forget plot] coordinates {%s};" % (col, coords((100 * r, y) for y, f, r in sel)))
        body.append("\\addplot[firsttry=%s, forget plot] coordinates {%s};" % (col, coords((100 * f, y) for y, f, r in sel)))
    body += ["\\addlegendimage{area legend, firsttry=grpClaude}\\addlegendentry{Claude}",
             "\\addlegendimage{area legend, firsttry=grpOpen}\\addlegendentry{open-weight}",
             "\\addlegendimage{area legend, firsttry=rkGrey}\\addlegendentry{first try}",
             "\\addlegendimage{area legend, repaired=rkGrey}\\addlegendentry{after repair}"]
    return axis("xbar, bar shift=0pt, bar width=4.5pt, scale only axis, width=0.46\\linewidth, height=7.8cm, xmin=0, xmax=100, "
                "xtick={0,25,50,75,100}, xmajorgrids, xlabel={pass rate (\\%%)}, ytick={0,...,%d}, yticklabels={%s}, "
                "ymin=-0.7, ymax=%g, legend columns=4, legend style={at={(1,1.02)}, anchor=south east}" % (n - 1, ticks(l for _, _, l in reversed(rows)), n - 0.3), body)


def fig_speed():
    small, large = speeds("small"), speeds("large")
    labels = sorted(small, key=lambda l: small[l][0])
    body = []
    for data, shift, mark, col, name in ((small, 0.17, "*", "seqDark", "small"), (large, -0.17, "square*", "seqLight", "large")):
        pts = " ".join("(%g,%g) += (%g,0) -= (%g,0)" % (data[l][0], y + shift, data[l][2] - data[l][0], data[l][0] - data[l][1])
                       for y, l in enumerate(labels))
        body.append("\\addplot[only marks, mark=%s, mark size=1.4pt, color=%s, error bars/.cd, x dir=both, x explicit] "
                    "coordinates {%s};\\addlegendentry{%s}" % (mark, col, pts, name))
    body.append("\\draw[rkGrey, dashed] (axis cs:1,-1) -- (axis cs:1,%d);" % len(labels))
    return axis("xmode=log, xmin=0.4, xmax=8, xtick={0.5,1,2,4}, xticklabels={0.5,1,2,4}, xmajorgrids, scale only axis, "
                "width=0.47\\linewidth, height=7.8cm, xlabel={speedup over gcc -O3 -march=native}, ytick={0,...,%d}, yticklabels={%s}, "
                "ymin=-0.7, ymax=%g, legend pos=south east" % (len(labels) - 1, ticks(labels), len(labels) - 0.3), body)


def fig_summary(cells):
    speed = speeds("small")
    first = {l: (srate(c, False), *sboot(c, False)) for l, c in cells.items()}
    body = []
    for col in ("grpClaude", "grpOpen"):
        pts = " ".join("(%g,%g) += (%g,%g) -= (%g,%g)" % (
            100 * f[0], speed[l][0], 100 * (f[2] - f[0]), speed[l][2] - speed[l][0], 100 * (f[0] - f[1]),
            speed[l][0] - speed[l][1]) for l, f in first.items() if colour(l) == col)
        body.append("\\addplot[only marks, mark=%s, mark size=1.4pt, color=%s, error bars/.cd, x dir=both, x explicit, "
                    "y dir=both, y explicit, error bar style={line width=0.3pt, opacity=0.5}] coordinates {%s};"
                    % ("*" if col == "grpClaude" else "triangle*", col, pts))
    for l, f in first.items():
        body.append("\\node[font=\\tiny, text=rkGrey, anchor=%s, inner sep=1.5pt] at (axis cs:%g,%g) {%s};"
                    % (SHORT[l][1], 100 * f[0], speed[l][0], SHORT[l][0]))
    for off, on in PAIRS:
        body.append("\\draw[->, rkGrey, line width=0.4pt] (axis cs:%g,%g) -- (axis cs:%g,%g);"
                    % (100 * first[off][0], speed[off][0], 100 * first[on][0], speed[on][0]))
    body.append("\\draw[rkGrey, dashed] (axis cs:0,1) -- (axis cs:100,1);")
    return axis("ymode=log, xmin=0, xmax=100, ymin=0.4, ymax=8, ytick={0.5,1,2,4}, yticklabels={0.5,1,2,4}, xmajorgrids, "
                "ymajorgrids, scale only axis, width=0.84\\linewidth, height=5cm, xlabel={first-try pass rate (\\%)}, "
                "ylabel={speedup over gcc -O3}", body)


def fig_failures():
    counts = collections.defaultdict(collections.Counter)
    for r in csv.DictReader(open(FAILURES)):
        if r["run"] in ("desc_full", "desc_refplan"):
            counts[(r["model"], r["run"])][r["category"]] += float(r["weight"])
    names = {model: label for run, model, label in VARIANTS if run == "desc_full"}
    rows = [(m, run) for m in names for run in ("desc_refplan", "desc_full")][::-1]
    labels = [names[m] + (" + plan" if run == "desc_refplan" else "") for m, run in rows]
    body = []
    for cat, name, col in CATEGORIES:
        if any(counts[k][cat] for k in rows):
            pts = coords((100 * counts[k][cat] / sum(counts[k].values()), y) for y, k in enumerate(rows))
            body.append("\\addplot[%s, draw=white, line width=0.4pt] coordinates {%s};\\addlegendentry{%s %s}"
                        % (col, pts, cat, name))
    return axis("xbar stacked, bar width=6pt, scale only axis, width=0.56\\linewidth, height=4.2cm, xmin=0, xmax=100, xtick={0,25,50,75,100}, "
                "xlabel={share of failed attempts (\\%%)}, ytick={0,...,%d}, yticklabels={%s}, ymin=-0.7, ymax=%g, "
                "legend columns=4, legend style={at={(1,1.03)}, anchor=south east}"
                % (len(rows) - 1, ticks(labels), len(rows) - 0.3), body)


def fig_repair(cells):
    panels = []
    for label in REPAIR:
        cs = cells[label]
        rep = [(sum(sum(tokens(r) for r in c[:k + 1]) for c in cs) / len(cs) / 1000,
                100 * sum(any(r["stage"] == "pass" for r in c[:k + 1]) for c in cs) / len(cs)) for k in range(6)]
        tasks = collections.defaultdict(list)
        for c in cs:
            tasks[(c[0]["kernel"], c[0]["level"])].append(c[0]["stage"] == "pass")
        t1 = sum(tokens(c[0]) for c in cs) / len(cs) / 1000
        res = [(k * t1, 100 * sum(1 - math.comb(len(t) - sum(t), k) / math.comb(len(t), k) for t in tasks.values() if len(t) >= k)
                / sum(len(t) >= k for t in tasks.values())) for k in range(1, 6)]
        panels.append("\\nextgroupplot[title={%s}]\n\\addplot[seqDark, mark=*, mark size=1pt] coordinates {%s};\n"
                      "\\addplot[seqLight, dashed, mark=o, mark size=1pt] coordinates {%s};" % (label, coords(rep), coords(res)))
    panels[0] += "\\addlegendentry{repair}\\addlegendentry{resampling}"
    return ("\\begin{tikzpicture}\n\\begin{groupplot}[%s, group style={group size=2 by %d, horizontal sep=0.7cm, "
            "vertical sep=1.1cm, xlabels at=edge bottom, ylabels at=edge left}, width=0.53\\linewidth, height=3.4cm, "
            "ymin=0, ymax=100, ytick={0,50,100}, ymajorgrids, xlabel={k tokens per cell}, ylabel={pass (\\%%)}, "
            "legend style={at={(0.98,0.05)}, anchor=south east}]\n%s\n\\end{groupplot}\n\\end{tikzpicture}\n"
            % (STYLE, math.ceil(len(REPAIR) / 2), "\n".join(panels)))


def fig_kernels(cells):
    labels = list(cells)
    panels = []
    for final, title in ((False, "first try"), (True, "after repair")):
        pts = " ".join("(%d,%d) [%g]" % (x, y, 100 * srate([c for c in cells[l] if c[0] == k], final))
                       for y, k in enumerate(KERNELS) for x, l in enumerate(labels))
        panels.append("\\nextgroupplot[title={%s}%s]\n\\addplot[matrix plot*, mesh/cols=%d, point meta=explicit] "
                      "coordinates {%s};" % (title, ", colorbar" if final else "", len(labels), pts))
    return ("\\begin{tikzpicture}\n\\begin{groupplot}[%s, group style={group size=2 by 1, horizontal sep=0.4cm, "
            "yticklabels at=edge left}, width=0.5\\textwidth, height=9cm, enlargelimits=false, y dir=reverse, "
            "colormap name=mako, point meta min=0, point meta max=100, "
            "xtick={0,...,%d}, xticklabels={%s}, xticklabel style={rotate=60, anchor=east, font=\\tiny}, "
            "ytick={0,...,%d}, yticklabels={%s}, yticklabel style={font=\\tiny\\ttfamily}, "
            "colorbar style={y dir=normal, width=0.2cm, ytick={0,50,100}, yticklabel style={font=\\tiny}}]\n%s\n\\end{groupplot}\n"
            "\\end{tikzpicture}\n" % (STYLE, len(labels) - 1, ticks(labels), len(KERNELS) - 1,
                                      ticks(k.replace("_", "\\_") for k in KERNELS), "\n".join(panels)))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--out", default=os.path.join(ROOT, "results", "paper_plots"))
    out = p.parse_args().out
    os.makedirs(out, exist_ok=True)
    # fig_failures (seven models) and fig_repair (fresh resampling, scripts/resample.py budget) are made separately; the old generators below are kept but not run.
    cells = load_strict()
    figures = {"fig_summary": fig_summary(cells), "fig_pass": fig_pass(cells), "fig_speed": fig_speed(),
               "fig_kernels": fig_kernels(cells)}
    for name, tex in figures.items():
        with open(os.path.join(out, name + ".tex"), "w") as f:
            f.write(tex)


if __name__ == "__main__":
    main()
