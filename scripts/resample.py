#!/usr/bin/env python3
# Repair vs resampling at equal token budget
# usage: python3 scripts/resample.py retro  [--results DIR]            current fig_repair formula + kernel-bootstrap CIs
#        python3 scripts/resample.py subset                            the stratified 12-kernel subset for the fresh run
#        python3 scripts/resample.py cost   [--results DIR]            cost estimate of the fresh run (from logged round-0 calls)
#        python3 scripts/resample.py budget [--results DIR] --fresh DIR [--fig OUT.tex]   budget curves, fresh resamples
# --results: the directory with desc_full, desc_thinking, desc_claude (default: $FREEZE_DIR, or freeze/ in the repository, if present; else ~/llm-asm-newmodels/results)

import argparse
import collections
import math
import os
import random
import statistics

from desc_repair import CATEGORY, trajectories
from gen_desc import load_records

FREEZE = os.environ.get("FREEZE_DIR", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "freeze"))
LIVE = os.path.expanduser("~/llm-asm-newmodels/results")
VARIANTS = [  # run, model label in the records, paper label
    ("desc_full", "zai-org/GLM-5.3-Flash", "GLM-5.3-Flash"),
    ("desc_full", "XiaomiMiMo/MiMo-V2.6-Pro-RL", "MiMo-V2.6-Pro"),
    ("desc_full", "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B", "Nemotron-3-Ultra"),
    ("desc_thinking", "deepseek-ai/DeepSeek-V4-Flash@reasoning-medium", "DeepSeek-V4-Flash (reasoning)"),
    ("desc_claude", "claude-haiku-4-5-20251001@thinking-on", "Claude Haiku 4.5"),
    ("desc_claude", "claude-sonnet-5@thinking-off", "Claude Sonnet 5 (no thinking)"),
    ("desc_full", "moonshotai/Kimi-K3", "Kimi-K3"),
    ("desc_full", "moonshotai/Kimi-K3.1-Pro", "Kimi-K3.1-Pro"),
    ("desc_claude", "claude-opus-5@thinking-on", "Claude Opus 5"),
    ("desc_claude", "claude-opus-5-5@thinking-on", "Claude Opus 5.5"),
    ("desc_claude", "claude-sonnet-5-5@thinking-on", "Claude Sonnet 5.5"),
    ("desc_claude", "claude-sonnet-5@thinking-on", "Claude Sonnet 5"),
    ("desc_claude", "claude-haiku-5-5@thinking-on", "Claude Haiku 5.5"),
    ("desc_full", "deepseek-ai/DeepSeek-V4-Flash", "DeepSeek-V4-Flash"),
    ("desc_full", "Qwen/Qwen3.8-27B@reasoning-none", "Qwen3.8-27B"),
]
FRESH = VARIANTS[:5]  # the five variants of the fresh resampling run
SUBSET_SEED = 8
N_BOOT = 2000


def results_dir(arg):
    if arg:
        return arg
    return os.path.join(FREEZE, "results") if os.path.exists(os.path.join(FREEZE, "FROZEN")) else LIVE


def tokens(r):
    """all tokens of one call: prompt (incl. previous answer and feedback in repair rounds; prompt_tokens already
    contains cached prompt tokens on both backends, the max() only guards records where it does not) + completion
    (incl. reasoning)"""
    u = r.get("usage") or {}
    cli = (u.get("input_tokens") or 0) + (u.get("cache_read_input_tokens") or 0) + (u.get("cache_creation_input_tokens") or 0)
    return max(u.get("prompt_tokens") or 0, cli) + (u.get("completion_tokens") or 0)


def tokens_paper(r):  # what paper_plots.py fig_repair counts
    u = r.get("usage") or {}
    return (u.get("prompt_tokens") or 0) + (u.get("completion_tokens") or 0)


def load(results, variants=VARIANTS):
    runs = {}
    out = {}
    for run, model, label in variants:
        if run not in runs:
            runs[run] = trajectories(load_records(os.path.join(results, run)))
        out[label] = [c for c in runs[run].values() if c[0]["model"] == model]
    return out


def by_kernel(cells):
    d = collections.defaultdict(list)
    for c in cells:
        d[c[0]["kernel"]].append(c)
    return d


# ---------------------------------------------------------------- retrospective estimate (current fig_repair formula)

def pass_at_k(cells, k):
    """unbiased pass@k per task (kernel, level) from its n first tries, 1 - C(n-c, k)/C(n, k), averaged over tasks with n >= k"""
    tasks = collections.defaultdict(list)
    for c in cells:
        tasks[(c[0]["kernel"], c[0]["level"])].append(c[0]["stage"] == "pass")
    vals = [1 - math.comb(len(t) - sum(t), k) / math.comb(len(t), k) for t in tasks.values() if len(t) >= k]
    return sum(vals) / len(vals) if vals else float("nan")


def retro_stats(cells, tok=tokens_paper):
    """repair: pass after repair at the mean token count of a full repair path T_rep.
    resampling: pass@k at k * t1 (t1 = mean first-try tokens), linearly interpolated at k_eff = T_rep / t1
    (pass@0 = 0; k_eff > 5 is capped at pass@5 and flagged)."""
    t1 = sum(tok(c[0]) for c in cells) / len(cells)
    t_rep = sum(sum(tok(r) for r in c) for c in cells) / len(cells)
    p_rep = sum(c[-1]["stage"] == "pass" for c in cells) / len(cells)
    k_eff = t_rep / t1
    curve = [0.0] + [pass_at_k(cells, k) for k in range(1, 6)]
    if k_eff >= 5:
        p_res, capped = curve[5], True
    else:
        lo = int(k_eff)
        p_res, capped = curve[lo] + (k_eff - lo) * (curve[lo + 1] - curve[lo]), False
    return dict(t1=t1, t_rep=t_rep, k_eff=k_eff, p_first=curve[1], p_rep=p_rep, p_res=p_res, diff=p_rep - p_res,
                capped=capped, p5=curve[5])


def boot(cells, stat, n=N_BOOT, seed=0):
    bk = by_kernel(cells)
    ks = sorted(bk)
    rng = random.Random(seed)
    vals = sorted(stat([c for k in rng.choices(ks, k=len(ks)) for c in bk[k]]) for _ in range(n))
    return vals[int(0.025 * n)], vals[int(0.975 * n)]


def cmd_retro(args):
    data = load(results_dir(args.results))
    print("| variant | cells | first try | after repair | t1 (k tok) | T_rep (k tok) | T_rep/t1 | resampling at T_rep "
          "| repair - resampling [95% CI] | same, with tokens() of the budget analysis |")
    print("|---|---|---|---|---|---|---|---|---|---|")
    for label, cells in data.items():
        if not cells:
            continue
        s = retro_stats(cells)
        lo, hi = boot(cells, lambda cs: retro_stats(cs)["diff"])
        s2 = retro_stats(cells, tokens)
        print(f"| {label} | {len(cells)} | {100 * s['p_first']:.0f} | {100 * s['p_rep']:.0f} | {s['t1'] / 1e3:.1f} | "
              f"{s['t_rep'] / 1e3:.1f} | {s['k_eff']:.2f}{' (capped at 5)' if s['capped'] else ''} | {100 * s['p_res']:.0f} | "
              f"{100 * s['diff']:+.0f} [{100 * lo:+.0f}, {100 * hi:+.0f}] | {100 * s2['diff']:+.0f} |")


# ---------------------------------------------------------------- subset and cost

def subset():
    """two kernels per category (6 categories x 2 = 12), drawn with a fixed seed"""
    rng = random.Random(SUBSET_SEED)
    cats = collections.defaultdict(list)
    for k, c in CATEGORY.items():
        if c not in ("hydro", "library"):
            cats[c].append(k)
    return sorted(k for c in sorted(cats) for k in rng.sample(sorted(cats[c]), 2))


def cmd_subset(args):
    print(" ".join(subset()))


def cmd_cost(args):
    data = load(results_dir(args.results), FRESH)
    ks = set(subset())
    total = 0
    print("| variant | round-0 calls on subset | mean tokens in / out | mean cost per first try | first-try pass (subset / all) "
          "| est. cost of 480 first tries | mean latency (s) |")
    print("|---|---|---|---|---|---|---|")
    for label, cells in data.items():
        first = [c[0] for c in cells if c[0]["kernel"] in ks]
        tin = statistics.mean((r.get("usage") or {}).get("prompt_tokens") or 0 for r in first)
        tout = statistics.mean((r.get("usage") or {}).get("completion_tokens") or 0 for r in first)
        cost = statistics.mean(r.get("cost_usd") or 0 for r in first)
        lat = statistics.mean(r.get("elapsed_seconds") or 0 for r in first)
        p_sub = sum(r["stage"] == "pass" for r in first) / len(first)
        p_all = sum(c[0]["stage"] == "pass" for c in cells) / len(cells)
        est = cost * 12 * 4 * args.samples
        total += est
        print(f"| {label} | {len(first)} | {tin:.0f} / {tout:.0f} | ${cost:.4f} | {100 * p_sub:.0f}% / {100 * p_all:.0f}% "
              f"| ${est:.2f} | {lat:.0f} |")
    print(f"\ntotal (cost_usd as logged; Claude via the CLI subscription is notional): ${total:.2f}")


# ---------------------------------------------------------------- budget curves with fresh resamples

def repair_pass_within(cell, budget):
    """a repair path passes within budget B if the round that passes ends with cumulative tokens <= B"""
    cum = 0
    for r in cell:
        cum += tokens(r)
        if cum > budget:
            return False
        if r["stage"] == "pass":
            return True
    return False


def resample_within(pool, budget, rng, n_perm=200):
    """pool: list of (tokens, passed, seconds, usd) of independent first tries of one task. Resampling with budget B
    takes first tries in random order (without replacement) as long as their cumulative tokens stay <= B, and stops at
    the first pass. Returns means over n_perm orders of: pass, tokens spent, usd spent, sequential latency (sum of
    seconds until the pass or the end), parallel latency (all tries that fit B sent at once: seconds of the fastest
    passing one, else of the slowest), pool exhausted before the budget (the pool, not B, limited the attempt)."""
    acc = [0.0] * 6
    for _ in range(n_perm):
        order = rng.sample(pool, len(pool))
        cum = 0
        batch = []
        for s in order:
            if cum + s[0] > budget:
                break
            cum += s[0]
            batch.append(s)
        else:
            acc[5] += not any(s[1] for s in batch)
        ok = any(s[1] for s in batch)
        upto = next((i for i, s in enumerate(batch) if s[1]), len(batch) - 1) + 1 if batch else 0
        acc[0] += ok
        acc[1] += sum(s[0] for s in batch[:upto])
        acc[2] += sum(s[3] for s in batch[:upto])
        acc[3] += sum(s[2] for s in batch[:upto])
        acc[4] += (min(s[2] for s in batch if s[1]) if ok else max((s[2] for s in batch), default=0))
    return [a / n_perm for a in acc]


def first_try(r):
    return (tokens(r), r["stage"] == "pass", r.get("elapsed_seconds") or 0, r.get("cost_usd") or 0)


def task_tables(rep_cells, fresh_cells, old_in_pool=False):
    rep = collections.defaultdict(list)
    for c in rep_cells:
        rep[(c[0]["kernel"], c[0]["level"])].append(c)
    pool = collections.defaultdict(list)
    for c in fresh_cells + (rep_cells if old_in_pool else []):
        if c[0].get("round") == 0 and c[0].get("stop_reason") != "api_error":
            pool[(c[0]["kernel"], c[0]["level"])].append(first_try(c[0]))
    return {t: (rep[t], pool[t]) for t in sorted(set(rep) & set(pool))}


def matched(tasks, rng_seed=0):
    """per task t: budget B_t = mean tokens of the task's repair paths (all rounds until pass or give-up);
    repair = share of the task's repair paths that pass, resampling = P(pass within B_t) from the fresh pool"""
    rng = random.Random(rng_seed)
    out = {}
    for t, (paths, pool) in tasks.items():
        b = statistics.mean(sum(tokens(r) for r in c) for c in paths)
        pr = statistics.mean(c[-1]["stage"] == "pass" for c in paths)
        usd = statistics.mean(sum(r.get("cost_usd") or 0 for r in c) for c in paths)
        lat = statistics.mean(sum(r.get("elapsed_seconds") or 0 for r in c) for c in paths)
        cap = statistics.mean(repair_pass_within(c, b) for c in paths)
        eq, b_eq, reached, eq_seq, eq_par = spend_matched_full(pool, b)
        out[t] = dict(b=b, rep=pr, rep_cap=cap, res_eq=eq, b_eq=b_eq, reached=reached, eq_seq=eq_seq, eq_par=eq_par, rep_usd=usd, rep_lat=lat, **dict(zip(
            ["res", "res_tok", "res_usd", "res_seq", "res_par", "exhausted"], resample_within(pool, b, rng))))
    return out


def spend_matched(pool, target, n_perm=200, seed=0):
    """resampling with the cap B* at which its expected token spend equals target (the task's mean repair spend),
    found by bisection; the same random orders for every B (common random numbers). Returns (P(pass), B*, reached):
    reached = False if even the whole pool spends less than target on average and still fails sometimes (then
    B* = whole pool and resampling is underestimated)."""
    top = sum(s[0] for s in pool)
    f = lambda b: resample_within(pool, b, random.Random(seed), n_perm)
    full = f(top)
    if full[1] < target:  # the pool limits resampling only where it can still fail
        return full[0], top, full[0] > 0.999
    lo, hi = 0.0, top
    for _ in range(30):
        mid = (lo + hi) / 2
        if f(mid)[1] < target:
            lo = mid
        else:
            hi = mid
    return f(hi)[0], hi, True


def spend_matched_full(pool, target, n_perm=100):
    p, b, reached = spend_matched(pool, target, n_perm)
    r = resample_within(pool, b, random.Random(0), n_perm)
    return p, b, reached, r[3], r[4]


def curve(tasks, budgets, rng_seed=0):
    """mean over tasks of P(pass within B), the same absolute B for every task; the resampling curve ends where the
    fresh pool runs out (and still fails) for more than 2% of the tasks, since beyond that it is only a lower bound"""
    rng = random.Random(rng_seed)
    rep, res = [], []
    for b in budgets:
        rep.append(statistics.mean(statistics.mean(repair_pass_within(c, b) for c in paths) for paths, _ in tasks.values()))
        rs = [resample_within(pool, b, rng, 100) for _, pool in tasks.values()]
        if statistics.mean(r[5] for r in rs) <= 0.02:
            res.append(statistics.mean(r[0] for r in rs))
    return rep, res


def kernel_boot(m, key_fn, n=N_BOOT, seed=0):
    kern = collections.defaultdict(list)
    for (k, _), v in m.items():
        kern[k].append(v)
    ks = sorted(kern)
    rng = random.Random(seed)
    vals = sorted(statistics.mean(key_fn(v) for k in rng.choices(ks, k=len(ks)) for v in kern[k]) for _ in range(n))
    return vals[int(0.025 * n)], vals[int(0.975 * n)]


def drift_ci(rcells, fcells, n=N_BOOT, seed=0):
    old, new = by_kernel(rcells), by_kernel(fcells)
    ks = sorted(set(old) & set(new))
    rate = lambda d, kk: statistics.mean(c[0]["stage"] == "pass" for k in kk for c in d[k])
    rng = random.Random(seed)
    vals = sorted(rate(new, kk) - rate(old, kk) for kk in (rng.choices(ks, k=len(ks)) for _ in range(n)))
    return f"{100 * (rate(new, ks) - rate(old, ks)):+.0f} [{100 * vals[int(.025 * n)]:+.0f}, {100 * vals[int(.975 * n)]:+.0f}]"


def cmd_budget(args):
    rep = load(results_dir(args.results), FRESH)
    fresh_runs = trajectories(load_records(args.fresh))
    ks = set(subset())
    rows, extra, figs, spend, drift = [], [], [], [], []
    for run, model, label in FRESH:
        fcells = [c for c in fresh_runs.values() if c[0]["model"] == model]
        rcells = [c for c in rep[label] if c[0]["kernel"] in ks]
        tasks = task_tables(rcells, fcells)
        if not tasks:
            rows.append(f"| {label} | 0 | not run |" + " |" * 8)
            continue
        m = matched(tasks)
        mean = lambda key: statistics.mean(v[key] for v in m.values())
        lo, hi = kernel_boot(m, lambda v: v["rep"] - v["res"])
        clo, chi = kernel_boot(m, lambda v: v["rep_cap"] - v["res"])
        elo, ehi = kernel_boot(m, lambda v: v["rep"] - v["res_eq"])
        n_pool = statistics.mean(len(p) for _, p in tasks.values())
        p1 = statistics.mean(s[1] for _, pool in tasks.values() for s in pool)
        t1 = statistics.mean(s[0] for _, pool in tasks.values() for s in pool)
        old1 = statistics.mean(c[0]["stage"] == "pass" for c in rcells)
        pooled = matched(task_tables(rcells, fcells, old_in_pool=True))
        pooled_diff = statistics.mean(v["rep"] - v["res"] for v in pooled.values())
        pooled_eq = statistics.mean(v["rep"] - v["res_eq"] for v in pooled.values())
        drift.append(f"| {label} | {100 * old1:.0f} | {100 * p1:.0f} | " + drift_ci(rcells, fcells) + " |")
        rows.append(f"| {label} | {len(tasks)} | {n_pool:.1f} | {100 * p1:.0f} ({100 * old1:.0f}) | {mean('b') / 1e3:.1f} "
                    f"({mean('b') / t1:.1f}x) | {100 * mean('rep'):.0f} | {100 * mean('res'):.0f} | "
                    f"{100 * (mean('rep') - mean('res')):+.0f} [{100 * lo:+.0f}, {100 * hi:+.0f}] | {100 * mean('rep_cap'):.0f}, "
                    f"{100 * (mean('rep_cap') - mean('res')):+.0f} [{100 * clo:+.0f}, {100 * chi:+.0f}] | {100 * pooled_diff:+.0f} | "
                    f"{100 * mean('exhausted'):.0f} |")
        spend.append(f"| {label} | {100 * mean('rep'):.0f} | {100 * mean('res_eq'):.0f} | {100 * (mean('rep') - mean('res_eq')):+.0f} "
                     f"[{100 * elo:+.0f}, {100 * ehi:+.0f}] | {100 * pooled_eq:+.0f} | {mean('b_eq') / mean('b'):.2f} | "
                     f"{100 * (1 - mean('reached')):.0f} | {mean('rep_lat'):.0f} / {mean('eq_seq'):.0f} / {mean('eq_par'):.0f} |")
        extra.append(f"| {label} | {mean('b') / 1e3:.1f} / {mean('res_tok') / 1e3:.1f} | "
                     f"{1e3 * mean('rep_usd'):.1f} / {1e3 * mean('res_usd'):.1f} | {mean('rep_lat'):.0f} / {mean('res_seq'):.0f} / "
                     f"{mean('res_par'):.0f} |")
        top = max(sum(tokens(r) for r in c) for paths, _ in tasks.values() for c in paths)
        grid = [top * i / 40 for i in range(41)]
        cr, cs = curve(tasks, grid)
        figs.append((label, [(g / 1e3, 100 * y) for g, y in zip(grid, cr)], [(g / 1e3, 100 * y) for g, y in zip(grid, cs)]))
    print("Per task (kernel, level) budget B_t = mean tokens of its repair paths; tokens = prompt (incl. previous answer "
          "and feedback) + completion (incl. reasoning) of every call.\n")
    print("| variant | tasks | fresh first tries per task | fresh first-try pass % (original 5 repeats) | B_t, mean k tok "
          "(x mean first try) | repair pass % | resampling pass % within B_t | difference, pts [95% CI, kernel bootstrap] "
          "| repair pass % with B_t as a hard cap, difference [CI] | difference with the original first tries added to the pool "
          "| pool exhausted before B_t (%) |")
    print("|---|---|---|---|---|---|---|---|---|---|---|")
    print("\n".join(rows))
    print("\nEqual expected spend: resampling cap B*_t chosen so that its mean token spend (it stops at the first pass) "
          "equals the task's mean repair spend B_t\n")
    print("| variant | repair pass % | resampling pass % at equal expected spend | difference, pts [95% CI] | same, original first tries added to the pool | mean B*_t / B_t "
          "| tasks where the pool runs out before B_t and can still fail (%) | latency s: repair / resampling sequential / "
          "resampling all-at-once |")
    print("|---|---|---|---|---|---|---|---|")
    print("\n".join(spend))
    print("\nDrift check: first-try pass rate of the original 5 repeats vs the fresh tries on the same tasks "
          "(difference fresh - original, 95% CI by kernel bootstrap)\n")
    print("| variant | original first try % | fresh first try % | difference, pts [95% CI] |")
    print("|---|---|---|---|")
    print("\n".join(drift))
    print("\nSpend and latency per task with resampling capped at B_t (means; latency = model time from elapsed_seconds, "
          "test time not included)\n")
    print("| variant | tokens spent, k: repair / resampling | cost, milli-USD: repair / resampling | latency s: repair "
          "(sequential) / resampling sequential / resampling all-at-once |")
    print("|---|---|---|---|")
    print("\n".join(extra))
    if args.fig and figs:
        with open(args.fig, "w") as f:
            f.write(figure(figs))


def figure(figs):
    def coords(pts):
        return " ".join("(%.3g,%.3g)" % p for p in pts)
    panels = []
    for label, rep, res in figs:
        panels.append("\\nextgroupplot[title={%s}]\n\\addplot[rkPlum, thick] coordinates {%s};\n"
                      "\\addplot[rkCoral, dashed, thick] coordinates {%s};" % (label, coords(rep), coords(res)))
    panels[0] += "\\addlegendentry{repair}\\addlegendentry{fresh resampling}"
    style = (r"axis lines*=left, axis line style={rkGrey}, tick style={rkGrey}, grid style={rkGrey!15, line width=0.4pt},"
             r" tick label style={font=\scriptsize, text=rkGrey}, label style={font=\footnotesize, text=rkGrey},"
             r" title style={font=\footnotesize}, legend style={draw=none, fill=none, font=\scriptsize, text=rkGrey},"
             r" legend cell align=left")
    return ("\\begin{tikzpicture}\n\\begin{groupplot}[%s, group style={group size=2 by %d, horizontal sep=0.7cm, "
            "vertical sep=1.1cm, xlabels at=edge bottom, ylabels at=edge left}, width=0.53\\linewidth, height=3.4cm, "
            "ymin=0, ymax=100, ytick={0,50,100}, ymajorgrids, xmin=0, xlabel={token budget per task (k)}, "
            "ylabel={pass within budget (\\%%)}, legend style={at={(0.98,0.05)}, anchor=south east}]\n%s\n"
            "\\end{groupplot}\n\\end{tikzpicture}\n" % (style, math.ceil(len(figs) / 2), "\n".join(panels)))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("cmd", choices=["retro", "subset", "cost", "budget"])
    p.add_argument("--results")
    p.add_argument("--fresh", help="run dir of the fresh resampling run")
    p.add_argument("--fig")
    p.add_argument("--samples", type=int, default=10)
    args = p.parse_args()
    {"retro": cmd_retro, "subset": cmd_subset, "cost": cmd_cost, "budget": cmd_budget}[args.cmd](args)


if __name__ == "__main__":
    main()
