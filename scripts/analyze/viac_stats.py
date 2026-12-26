#!/usr/bin/env python3
# Statistics: level effect (TOST, rates per level, level x variant tests), reasoning effects (for the TOST margin),
# application and library-grade kernels against the textbook kernels (paired by variant, bootstrap over kernels)
# usage: python3 scripts/analyze/viac_stats.py [--results DIR] [--lib-extra DIR ...] [--perms N] > report.md
# --results: directory with desc_full, desc_claude, desc_thinking, desc_spark, desc_lib (default: data/freeze/results);
#   --lib-extra: further desc_lib dirs whose shards are merged
#   (identical lines are dropped, so shards that exist in both dirs count once)

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import collections
import json
import math
import os
import random

import numpy as np
from scipy import stats

from desc_repair import trajectories
from gen_desc import log_files
from md import heading, table
from paths import FREEZE, REPO

LEVELS = ["L0", "L1", "L2", "L3"]
VARIANTS = [
    ("desc_claude", "claude-opus-5@thinking-on", "Claude Opus 5"),
    ("desc_claude", "claude-opus-5-5@thinking-on", "Claude Opus 5.5"),
    ("desc_full", "moonshotai/Kimi-K3.1-Pro", "Kimi-K3.1-Pro"),
    ("desc_claude", "claude-sonnet-5-5@thinking-on", "Claude Sonnet 5.5"),
    ("desc_claude", "claude-haiku-5-5@thinking-on", "Claude Haiku 5.5"),
    ("desc_claude", "claude-sonnet-5@thinking-on", "Claude Sonnet 5"),
    ("desc_full", "moonshotai/Kimi-K3", "Kimi-K3"),
    ("desc_claude", "claude-opus-5@thinking-off", "Claude Opus 5 (no thinking)"),
    ("desc_full", "XiaomiMiMo/MiMo-V2.6-Pro-RL", "MiMo-V2.6-Pro-RL"),
    ("desc_claude", "claude-sonnet-5@thinking-off", "Claude Sonnet 5 (no thinking)"),
    ("desc_thinking", "deepseek-ai/DeepSeek-V4-Flash@reasoning-medium", "DeepSeek-V4-Flash (reasoning)"),
    ("desc_claude", "claude-haiku-4-5-20251001@thinking-on", "Claude Haiku 4.5"),
    ("desc_full", "zai-org/GLM-5.3-Flash", "GLM-5.3-Flash"),
    ("desc_thinking", "zai-org/GLM-5.3-Flash@reasoning-none", "GLM-5.3-Flash (no reasoning)"),
    ("desc_claude", "claude-haiku-4-5-20251001@thinking-off", "Claude Haiku 4.5 (no thinking)"),
    ("desc_full", "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B", "Nemotron-3-Ultra"),
    ("desc_full", "deepseek-ai/DeepSeek-V4-Flash", "DeepSeek-V4-Flash"),
    ("desc_thinking", "XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none", "MiMo-V2.6-Pro-RL (no reasoning)"),
    ("desc_full", "Qwen/Qwen3.8-27B@reasoning-none", "Qwen3.8-27B"),
    ("desc_thinking", "Qwen/Qwen3.8-27B@reasoning-low", "Qwen3.8-27B (reasoning)"),
    ("desc_thinking", "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none", "Nemotron-3-Ultra (no reasoning)"),
]
# (without, with) reasoning
REASONING = [("Claude Opus 5 (no thinking)", "Claude Opus 5"), ("Claude Sonnet 5 (no thinking)", "Claude Sonnet 5"),
             ("Claude Haiku 4.5 (no thinking)", "Claude Haiku 4.5"), ("DeepSeek-V4-Flash", "DeepSeek-V4-Flash (reasoning)"),
             ("Qwen3.8-27B", "Qwen3.8-27B (reasoning)"), ("GLM-5.3-Flash (no reasoning)", "GLM-5.3-Flash"),
             ("MiMo-V2.6-Pro-RL (no reasoning)", "MiMo-V2.6-Pro-RL"),
             ("Nemotron-3-Ultra (no reasoning)", "Nemotron-3-Ultra")]
MARGINS = [5, 7.5, 10, 15]


def load_cells(dirs):
    seen, records = set(), []
    for d in dirs:
        for path in log_files(d):
            for line in open(path):
                line = line.strip()
                if line and line not in seen:
                    seen.add(line)
                    records.append(json.loads(line))
    return [c for c in trajectories(records).values() if c[0]["stage"] != "no_answer"]


def passed(cell, final):
    return (cell[-1] if final else cell[0])["stage"] == "pass"


def rate(cells, final):
    return sum(passed(c, final) for c in cells) / len(cells) if cells else float("nan")


def pts(x):
    return f"{100 * x:+.0f}"


def ci(lo, hi):
    return f"[{100 * lo:+.0f}, {100 * hi:+.0f}]"


def level_diff(cells, final):
    # exactly as desc_analysis.py: per-kernel L3 - L0 rate, kernels resampled, 2000 resamples, Random(0)
    by = collections.defaultdict(list)
    for c in cells:
        by[c[0]["kernel"], c[0]["level"]].append(c)
    diff = {k: rate(by[k, "L3"], final) - rate(by[k, "L0"], final)
            for k in sorted({c[0]["kernel"] for c in cells}) if by[k, "L0"] and by[k, "L3"]}
    ks = list(diff)
    rng = random.Random(0)
    boots = sorted(sum(diff[k] for k in rng.choices(ks, k=len(ks))) / len(ks) for _ in range(2000))
    return sum(diff.values()) / len(ks), boots, diff


def paired_diff(a, b, final, n=2000, seed=0):
    # b - a on cells present in both (same kernel, level, repeat), bootstrap over kernels (as desc_compare.diff)
    key = lambda c: (c[0]["kernel"], c[0]["level"], c[0]["repeat"])
    A, B = {key(c): c for c in a}, {key(c): c for c in b}
    pairs = [(A[k], B[k]) for k in sorted(A.keys() & B.keys())]
    by = collections.defaultdict(list)
    for p in pairs:
        by[p[0][0]["kernel"]].append(p)
    ks = list(by)
    stat = lambda ps: sum(passed(q, final) - passed(p, final) for p, q in ps) / len(ps)
    rng = random.Random(seed)
    vals = sorted(stat([p for k in rng.choices(ks, k=len(ks)) for p in by[k]]) for _ in range(n))
    return len(pairs), stat(pairs), vals[int(0.025 * n)], vals[int(0.975 * n)]


# ---------- level x variant: fixed-effects logistic regression and permutation tests ----------

def design(cells, labels, final, interaction):
    # rows: cells of strata (variant, kernel) that are not constant; columns: stratum dummies, level L1-L3,
    # level x variant (L1-L3 x variants other than the first informative one)
    strata = collections.defaultdict(list)
    for v, c in zip(labels, cells):
        strata[v, c[0]["kernel"]].append((v, c))
    rows = [(s, v, c) for s, members in strata.items() if 0 < sum(passed(c, final) for _, c in members) < len(members)
            for v, c in members]
    sidx = {s: i for i, s in enumerate(sorted({s for s, _, _ in rows}))}
    vs = sorted({v for _, v, _ in rows})
    vidx = {v: i for i, v in enumerate(vs[1:])}
    ncol = len(sidx) + 3 + (3 * len(vidx) if interaction else 0)
    X = np.zeros((len(rows), ncol))
    y = np.zeros(len(rows))
    for i, (s, v, c) in enumerate(rows):
        X[i, sidx[s]] = 1
        lv = LEVELS.index(c[0]["level"])
        if lv:
            X[i, len(sidx) + lv - 1] = 1
            if interaction and v in vidx:
                X[i, len(sidx) + 3 + 3 * vidx[v] + lv - 1] = 1
        y[i] = passed(c, final)
    return X, y, len(vs)


def logit_deviance(X, y, ridge=1e-6, iters=200):
    beta = np.zeros(X.shape[1])
    dev_old = math.inf
    for _ in range(iters):
        eta = np.clip(X @ beta, -30, 30)
        p = 1 / (1 + np.exp(-eta))
        w = np.maximum(p * (1 - p), 1e-10)
        g = X.T @ (y - p) - ridge * beta
        H = (X * w[:, None]).T @ X + ridge * np.eye(X.shape[1])
        beta = beta + np.linalg.solve(H, g)
        eta = np.clip(X @ beta, -30, 30)
        p = np.clip(1 / (1 + np.exp(-eta)), 1e-15, 1 - 1e-15)
        dev = -2 * np.sum(y * np.log(p) + (1 - y) * np.log(1 - p))
        if abs(dev_old - dev) < 1e-8:
            break
        dev_old = dev
    return dev


def lr_tests(cells, labels, final):
    X1, y, nv = design(cells, labels, final, True)
    X0, _, _ = design(cells, labels, final, False)
    d1, d0 = logit_deviance(X1, y), logit_deviance(X0, y)
    Xn = X0[:, :-3]
    dn = logit_deviance(Xn, y)
    df_int = X1.shape[1] - X0.shape[1]
    return {"rows": len(y), "variants": nv, "lr_int": d0 - d1, "df_int": df_int, "p_int": stats.chi2.sf(d0 - d1, df_int),
            "lr_main": dn - d0, "p_main": stats.chi2.sf(dn - d0, 3)}


def blocks(cells, labels, final):
    # (variant, kernel, repeat) blocks with all four levels; returns y[block, level] and the variant of each block
    by = {}
    for v, c in zip(labels, cells):
        by[v, c[0]["kernel"], c[0]["repeat"], c[0]["level"]] = passed(c, final)
    keys = sorted({k[:3] for k in by})
    keys = [k for k in keys if all((*k, l) in by for l in LEVELS)]
    Y = np.array([[by[(*k, l)] for l in LEVELS] for k in keys], dtype=float)
    return Y, [k[0] for k in keys]


def perm_tests(Y, bvar, n, seed=0):
    # statistics on the variant x level table of pass counts; null: levels exchangeable within each block
    variants = sorted(set(bvar))
    vi = np.array([variants.index(v) for v in bvar])
    G = np.zeros((len(variants), len(Y)))
    G[vi, np.arange(len(Y))] = 1
    nb = G.sum(1)

    def stat(Yp):
        P = (G @ Yp) / nb[:, None]                 # variant x level pass rate
        rowm = P.mean(1, keepdims=True)
        colm = (nb[:, None] * P).sum(0) / nb.sum()
        tot = colm.mean()
        main = nb.sum() * np.sum((colm - tot) ** 2)
        inter = np.sum(nb[:, None] * (P - rowm - colm[None, :] + tot) ** 2)
        per = nb * np.sum((P - rowm) ** 2, 1)
        d30 = P[:, 3] - P[:, 0]
        return main, inter, per, d30

    obs = stat(Y)
    rng = np.random.default_rng(seed)
    ge_main = ge_int = 0
    ge_per = np.zeros(len(variants))
    for _ in range(n):
        idx = np.argsort(rng.random(Y.shape), axis=1)
        Yp = np.take_along_axis(Y, idx, 1)
        m, i, p, _ = stat(Yp)
        ge_main += m >= obs[0] - 1e-12
        ge_int += i >= obs[1] - 1e-12
        ge_per += p >= obs[2] - 1e-12
    return variants, (ge_main + 1) / (n + 1), (ge_int + 1) / (n + 1), (ge_per + 1) / (n + 1)


def holm(ps):
    order = sorted(range(len(ps)), key=lambda i: ps[i])
    adj, run = [0.0] * len(ps), 0.0
    for r, i in enumerate(order):
        run = max(run, min(1.0, (len(ps) - r) * ps[i]))
        adj[i] = run
    return adj


# ---------- application / library-grade vs textbook ----------

def two_sample(groups, final, n=2000, seed=0):
    # groups: label -> (textbook cells, other cells); kernels of each set resampled independently, the same
    # resample used for every variant; returns per-variant (diff, lo, hi) and the macro mean over variants
    tk = sorted({c[0]["kernel"] for t, _ in groups.values() for c in t})
    ok = sorted({c[0]["kernel"] for _, o in groups.values() for c in o})

    def counts(cells, kernels):
        by = collections.Counter((c[0]["kernel"]) for c in cells)
        ps = collections.Counter(c[0]["kernel"] for c in cells if passed(c, final))
        return np.array([by[k] for k in kernels], float), np.array([ps[k] for k in kernels], float)

    labels = list(groups)
    T = [counts(groups[l][0], tk) for l in labels]
    O = [counts(groups[l][1], ok) for l in labels]
    rng = random.Random(seed)

    def stat(wt, wo):
        d = []
        for (tn, tp), (on, op) in zip(T, O):
            d.append((wo @ op) / (wo @ on) - (wt @ tp) / (wt @ tn) if wo @ on > 0 and wt @ tn > 0 else float("nan"))
        return np.array(d)

    obs = stat(np.ones(len(tk)), np.ones(len(ok)))
    boots = []
    for _ in range(n):
        wt = np.bincount([tk.index(k) for k in rng.choices(tk, k=len(tk))], minlength=len(tk)).astype(float)
        wo = np.bincount([ok.index(k) for k in rng.choices(ok, k=len(ok))], minlength=len(ok)).astype(float)
        boots.append(stat(wt, wo))
    B = np.array(boots)
    per = {l: (obs[i], np.nanpercentile(B[:, i], 2.5), np.nanpercentile(B[:, i], 97.5)) for i, l in enumerate(labels)}
    macro = B.mean(1) if not np.isnan(B).any() else np.nanmean(B, 1)
    return per, (obs.mean(), np.percentile(macro, 2.5), np.percentile(macro, 97.5))


def pooled_two_sample(groups, final, n=2000, seed=0):
    # all variants' cells pooled per set (cell-weighted), kernels resampled as above
    t = [c for a, _ in groups.values() for c in a]
    o = [c for _, b in groups.values() for c in b]
    per, _ = two_sample({"pooled": (t, o)}, final, n, seed)
    return per["pooled"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--results", default=FREEZE)
    ap.add_argument("--lib-extra", nargs="*", default=[])
    ap.add_argument("--perms", type=int, default=10000)
    ap.add_argument("--json", help="write the main numbers to this file")
    args = ap.parse_args()
    R = args.results
    out = {}

    runs = {r: load_cells([os.path.join(R, r)]) for r in ("desc_full", "desc_claude", "desc_thinking", "desc_spark")}
    runs["desc_lib"] = load_cells([os.path.join(R, "desc_lib")] + args.lib_extra)
    V = {label: [c for c in runs[run] if c[0]["model"] == model] for run, model, label in VARIANTS}
    labels = [l for _, _, l in VARIANTS]
    print(f"Source: {os.path.relpath(R, REPO)} (+ desc_lib extra: {', '.join(args.lib_extra) or '-'})\n")

    heading("Answered textbook cells per variant and level")
    table(["variant", "cells"] + LEVELS + ["kernels"],
          [[l, len(V[l])] + [sum(c[0]["level"] == lv for c in V[l]) for lv in LEVELS]
           + [len({c[0]["kernel"] for c in V[l]})] for l in labels])

    heading("Pass rate per level (first try / after repair)")
    table(["variant"] + LEVELS + ["all"],
          [[l] + [f"{100 * rate([c for c in V[l] if c[0]['level'] == lv], False):.0f} / "
                  f"{100 * rate([c for c in V[l] if c[0]['level'] == lv], True):.0f}" for lv in LEVELS]
           + [f"{100 * rate(V[l], False):.0f} / {100 * rate(V[l], True):.0f}"] for l in labels])
    print("Mean over variants (each variant weighted equally): " + "; ".join(
        f"{lv} {100 * sum(rate([c for c in V[l] if c[0]['level'] == lv], False) for l in labels) / len(labels):.1f} / "
        f"{100 * sum(rate([c for c in V[l] if c[0]['level'] == lv], True) for l in labels) / len(labels):.1f}"
        for lv in LEVELS) + "\n")
    out["level_rates"] = {l: {lv: [rate([c for c in V[l] if c[0]["level"] == lv], f) for f in (False, True)]
                              for lv in LEVELS} for l in labels}

    heading("Reasoning effects (with - without, paired cells, 95% CI, bootstrap over kernels)")
    rows, effects = [], {}
    for off, on in REASONING:
        r = [paired_diff(V[off], V[on], f) for f in (False, True)]
        effects[on] = r
        rows.append([f"{on} vs {off}", r[0][0]] + [f"{pts(d)} {ci(lo, hi)}" for _, d, lo, hi in r])
    table(["pair", "cells", "first try", "after repair"], rows)
    sig = [(abs(r[0][1]), on) for on, r in effects.items() if r[0][2] > 0 or r[0][3] < 0]
    smallest = min(sig) if sig else None
    if smallest:
        print(f"Smallest first-try reasoning effect whose 95% CI excludes zero: {100 * smallest[0]:.1f} pts ({smallest[1]}); "
              f"half of it: {50 * smallest[0]:.1f} pts\n")
    out["reasoning"] = {on: [{"cells": n, "diff": d, "lo": lo, "hi": hi} for n, d, lo, hi in r] for on, r in effects.items()}
    out["smallest_reasoning"] = smallest

    for final in (False, True):
        name = "after repair" if final else "first try"
        heading(f"Level effect L3 - L0, {name}: 95% and 90% intervals (bootstrap over kernels, 2000, seed 0), TOST")
        rows, eq = [], collections.Counter()
        res = {}
        for l in labels:
            mean, boots, diff = level_diff(V[l], final)
            lo95, hi95, lo90, hi90 = boots[50], boots[1949], boots[100], boots[1899]
            res[l] = {"diff": mean, "lo95": lo95, "hi95": hi95, "lo90": lo90, "hi90": hi90}
            flags = []
            for m in MARGINS:
                inside = -m / 100 < lo90 and hi90 < m / 100
                eq[m] += inside
                flags.append("yes" if inside else "no")
            rows.append([l, len(diff), f"{100 * mean:+.1f}", ci(lo95, hi95), ci(lo90, hi90),
                         f"{abs(100 * max(-lo90, hi90)):.1f}"] + flags)
        table(["variant", "kernels", "L3 - L0", "95% CI", "90% CI", "max |90% bound|"]
              + [f"equiv. ±{m}" for m in MARGINS], rows)
        print("Variants equivalent (90% interval inside the margin): "
              + ", ".join(f"±{m}: {eq[m]} of {len(labels)}" for m in MARGINS) + "\n")
        # macro mean over variants of the per-kernel L3 - L0 difference, the same kernel resample for every variant
        diffs = [level_diff(V[l], final)[2] for l in labels]
        ks = sorted(set.intersection(*(set(d) for d in diffs)))
        rng = random.Random(0)
        macro = lambda sample: sum(sum(d[k] for k in sample) / len(sample) for d in diffs) / len(diffs)
        boots = sorted(macro(rng.choices(ks, k=len(ks))) for _ in range(2000))
        m = macro(ks)
        print(f"Mean over the {len(labels)} variants: L3 - L0 {100 * m:+.1f} pts, 95% {ci(boots[50], boots[1949])}, "
              f"90% {ci(boots[100], boots[1899])}\n")
        out["level_" + ("repair" if final else "first")] = {"per_variant": res, "equivalent": dict(eq),
                                                            "macro": [m, boots[50], boots[1949], boots[100], boots[1899]]}

    heading("Level x variant tests (all 21 variants, cells with all four levels)")
    cells = [c for l in labels for c in V[l]]
    clabels = [l for l in labels for _ in V[l]]
    rows = []
    for final in (False, True):
        lr = lr_tests(cells, clabels, final)
        Y, bvar = blocks(cells, clabels, final)
        variants, p_main, p_int, p_per = perm_tests(Y, bvar, args.perms)
        adj = holm(list(p_per))
        name = "after repair" if final else "first try"
        out["tests_" + ("repair" if final else "first")] = {
            "lr": lr, "perm_main": p_main, "perm_int": p_int, "blocks": len(Y),
            "per_variant_p": dict(zip(variants, map(float, p_per))), "per_variant_holm": dict(zip(variants, adj))}
        rows.append([name, f"LR (stratum = variant x kernel fixed effects), {lr['rows']} cells in non-constant strata",
                     f"chi2 = {lr['lr_main']:.1f}, df 3, p = {lr['p_main']:.3g}",
                     f"chi2 = {lr['lr_int']:.1f}, df {lr['df_int']}, p = {lr['p_int']:.3g}"])
        rows.append([name, f"permutation of levels within (variant, kernel, repeat), {len(Y)} blocks, {args.perms} perms",
                     f"p = {p_main:.3g}", f"p = {p_int:.3g}"])
        heading(f"Per-variant level effect (any of L0-L3), permutation within blocks, {name}")
        table(["variant", "p", "Holm-adjusted p"],
              [[v, f"{p:.3g}", f"{a:.3g}"] for v, p, a in sorted(zip(variants, p_per, adj), key=lambda x: x[1])])
    heading("Summary of the level tests")
    table(["endpoint", "test", "level main effect", "level x variant"], rows)

    heading("Application and library-grade kernels minus textbook kernels "
            "(per variant, 95% CI, kernels of each set resampled independently)")
    for run, name in (("desc_spark", "application"), ("desc_lib", "library-grade")):
        groups = {}
        for r, model, l in VARIANTS:
            other = [c for c in runs[run] if c[0]["model"] == model]
            if other:
                groups[l] = (V[l], other)
        rows, res = [], {}
        per = [two_sample(groups, f) for f in (False, True)]
        pooled = [pooled_two_sample(groups, f) for f in (False, True)]
        for l in groups:
            o = groups[l][1]
            rows.append([l, len(o), len({c[0]["kernel"] for c in o}), f"{100 * rate(o, False):.0f}", f"{100 * rate(o, True):.0f}"]
                        + [f"{pts(d)} {ci(lo, hi)}" for d, lo, hi in (per[0][0][l], per[1][0][l])])
            res[l] = {"cells": len(o), "first": rate(o, False), "repair": rate(o, True),
                      "d_first": per[0][0][l], "d_repair": per[1][0][l]}
        rows.append([f"mean over {len(groups)} variants", "", "", "", ""]
                    + [f"{pts(d)} {ci(lo, hi)}" for d, lo, hi in (per[0][1], per[1][1])])
        rows.append(["all cells pooled", sum(len(g[1]) for g in groups.values()), "", "", ""]
                    + [f"{pts(d)} {ci(lo, hi)}" for d, lo, hi in pooled])
        heading(f"{name} kernels ({run})")
        table(["variant", "cells", "kernels", "first %", "repair %", "- textbook, first", "- textbook, repair"], rows)
        if "Kimi-K3" in groups:
            g2 = {l: g for l, g in groups.items() if l != "Kimi-K3"}
            p2 = [two_sample(g2, f)[1] for f in (False, True)]
            print(f"Mean over {len(g2)} variants without Kimi-K3: first {pts(p2[0][0])} {ci(*p2[0][1:])}, "
                  f"repair {pts(p2[1][0])} {ci(*p2[1][1:])}\n")
        out[run] = {"per_variant": res, "macro": [per[0][1], per[1][1]], "pooled": pooled}
        levels = [f"{lv} {100 * rate([c for g in groups.values() for c in g[1] if c[0]['level'] == lv], False):.0f}%"
                  for lv in LEVELS]
        print(f"{name}: first-try pass rate by level over all variants' cells: {', '.join(levels)}\n")

    if args.json:
        json.dump(out, open(args.json, "w"), indent=1, default=float)


if __name__ == "__main__":
    main()
