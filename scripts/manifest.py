#!/usr/bin/env python3
# result manifest of the frozen data set: one row per (run, variant, kernel set) with the model id, display name,
# reasoning setting, cells expected / attempted / answered / no answer / interrupted, pass first try and after repair,
# and the paper's cohort; optional check against the pass-rate table of the paper (tab:pass)
# usage: python3 scripts/manifest.py --results ~/paper_gaps/freeze/results [--out manifest.csv] [--check-tab 05-results.tex]
#
# Definitions (as the paper's scripts: desc_repair.trajectories, desc_analysis.rate):
#   attempted   cells with at least one record
#   complete    cells with a complete try (last record has stop_reason); trajectories() keeps the last complete try
#   answered    complete cells whose first round is not no_answer
#   no_answer   expected - answered (cells never answered, including cells never attempted)
#   interrupted complete cells whose repair ended in a gateway error before a pass (classify() == "interrupted")
#   pass_first / pass_repair: answered cells passing in round 0 / in the last round of the kept try
#   rate denominators: answered cells (a no-answer cell is excluded, not counted as a failure)
#   delta_L3_L0: mean over kernels of the L3 minus L0 first-try rate, in points (desc_analysis.py "Level effect")

import argparse
import collections
import csv
import json
import os
import re
from fractions import Fraction
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from desc_repair import CATEGORY, classify, trajectories  # noqa: E402
from gen_desc import load_records, log_files  # noqa: E402

RUNS = ["desc_full", "desc_claude", "desc_viac", "desc_thinking", "desc_spark", "desc_lib", "desc_plan", "desc_refplan"]
LEVELS = ["L0", "L1", "L2", "L3"]
REPEATS = 5
TEXTBOOK = ["axpy", "dot", "nrm2", "scal", "atax", "bicg", "gemver", "gesummv", "mvt", "trmv", "gemm", "2mm", "3mm",
            "syrk", "trmm", "jacobi1d", "jacobi2d", "heat3d", "prefix_sum", "histogram", "popcount", "spmv",
            "lower_bound", "sort8"]
KERNEL_SETS = {"textbook": TEXTBOOK,
               "spark": [k for k, c in CATEGORY.items() if c == "hydro"],
               "library": [k for k, c in CATEGORY.items() if c == "library"]}
# desc_thinking default-reasoning control slices of GLM, Nemotron and MiMo: 24 kernels x L0, L3 x repeats 0-1
SLICE = {"levels": ["L0", "L3"], "repeats": 2}
SLICED = {("desc_thinking", "zai-org/GLM-5.3-Flash"), ("desc_thinking", "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B"),
          ("desc_thinking", "XiaomiMiMo/MiMo-V2.6-Pro-RL")}

# model id (gateway / CLI id) -> display name as in the paper, open-weight or not, default reasoning setting
MODELS = {
    "claude-opus-5": ("Claude Opus 5", False),
    "claude-opus-5-5": ("Claude Opus 5.5", False),
    "claude-sonnet-5": ("Claude Sonnet 5", False),
    "claude-sonnet-5-5": ("Claude Sonnet 5.5", False),
    "claude-haiku-5-5": ("Claude Haiku 5.5", False),
    "claude-haiku-4-5-20251001": ("Claude Haiku 4.5", False),
    "moonshotai/Kimi-K3": ("Kimi-K3", True),
    "moonshotai/Kimi-K3.1-Pro": ("Kimi-K3.1-Pro", True),
    "XiaomiMiMo/MiMo-V2.6-Pro-RL": ("MiMo-V2.6-Pro-RL", True),
    "zai-org/GLM-5.3-Flash": ("GLM-5.3-Flash", True),
    "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B": ("Nemotron-3-Ultra", True),
    "deepseek-ai/DeepSeek-V4-Flash": ("DeepSeek-V4-Flash", True),
    "Qwen/Qwen3.8-27B": ("Qwen3.8-27B", True),
}
# variant suffix -> (reasoning setting, display suffix); "" = the model's default (reasoning on for the open-weight
# models except Qwen, whose default in the paper is reasoning-none)
SUFFIX = {"": ("default", ""), "@thinking-on": ("thinking on", ""), "@thinking-off": ("thinking off", " (no thinking)"),
          "@reasoning-none": ("reasoning none", " (no reasoning)"), "@reasoning-low": ("reasoning low", " (reasoning)"),
          "@reasoning-medium": ("reasoning medium", " (reasoning)")}
# the 21 textbook variants of tab:pass: (run, variant)
TAB_PASS = [("desc_claude", f"{m}@thinking-on") for m in ("claude-opus-5", "claude-opus-5-5", "claude-sonnet-5",
                                                          "claude-sonnet-5-5", "claude-haiku-5-5", "claude-haiku-4-5-20251001")] \
    + [("desc_claude", f"{m}@thinking-off") for m in ("claude-opus-5", "claude-sonnet-5", "claude-haiku-4-5-20251001")] \
    + [("desc_full", m) for m in ("moonshotai/Kimi-K3", "moonshotai/Kimi-K3.1-Pro", "XiaomiMiMo/MiMo-V2.6-Pro-RL",
                                  "zai-org/GLM-5.3-Flash", "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B",
                                  "deepseek-ai/DeepSeek-V4-Flash", "Qwen/Qwen3.8-27B@reasoning-none")] \
    + [("desc_thinking", m) for m in ("deepseek-ai/DeepSeek-V4-Flash@reasoning-medium", "zai-org/GLM-5.3-Flash@reasoning-none",
                                      "XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none", "Qwen/Qwen3.8-27B@reasoning-low",
                                      "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none")]
# display names that differ from the generated ones (the paper's own spelling)
TAB_NAMES = {"Qwen/Qwen3.8-27B@reasoning-none": "Qwen3.8-27B", "zai-org/GLM-5.3-Flash@reasoning-none": "GLM-5.3-Flash (``no reasoning'')"}
# runs whose cohort is "every variant in the run" (Spark and library-grade: 7 open-weight + 9 Claude = 16 variants)
FULL_COHORT = {"desc_spark": "spark", "desc_lib": "library"}


def split_variant(label):
    i = label.find("@")
    return (label, "") if i < 0 else (label[:i], label[i:])


def display(label):
    model, suffix = split_variant(label)
    name = MODELS[model][0]
    if model == "Qwen/Qwen3.8-27B" and suffix == "@reasoning-none":
        return name  # Qwen's paper default
    return name + SUFFIX[suffix][1]


def reasoning(label):
    model, suffix = split_variant(label)
    if model == "Qwen/Qwen3.8-27B" and suffix == "@reasoning-none":
        return "reasoning none (default)"
    if suffix == "" and model in MODELS:
        return "default (reasoning on)" if MODELS[model][1] else "default"
    return SUFFIX[suffix][0]


def kernel_set(kernel):
    for name, kernels in KERNEL_SETS.items():
        if kernel in kernels:
            return name
    raise SystemExit(f"unknown kernel {kernel}")


def expected_cells(run, model, kset):
    model_base = model
    levels, repeats = (SLICE["levels"], SLICE["repeats"]) if (run, model_base) in SLICED else (LEVELS, REPEATS)
    return {(k, l, r) for k in KERNEL_SETS[kset] for l in levels for r in range(repeats)}


def pct(n, d):
    return round(Fraction(100 * n, d)) if d else None  # exact, ties to even (as Python's float formatting)


def level_effect(answered):
    # as desc_analysis.py ("Level effect"): mean over kernels of (L3 rate - L0 rate), first try, in points
    diff = []
    for k in sorted({c[0]["kernel"] for c in answered}):
        a = [c for c in answered if c[0]["kernel"] == k and c[0]["level"] == "L0"]
        b = [c for c in answered if c[0]["kernel"] == k and c[0]["level"] == "L3"]
        if a and b:
            diff.append(Fraction(sum(c[0]["stage"] == "pass" for c in b), len(b))
                        - Fraction(sum(c[0]["stage"] == "pass" for c in a), len(a)))
    return 100 * sum(diff) / len(diff) if diff else None  # exact Fraction


def load(results, run, exclude=(), add=()):
    # load_records with shard files left out (run/shard.jsonl) or added (run=path): to rebuild an earlier data state
    if not exclude and not add:
        return load_records(os.path.join(results, run))
    recs = []
    paths = [p for p in log_files(os.path.join(results, run)) if f"{run}/{os.path.basename(p)}" not in exclude]
    paths += [a.split("=", 1)[1] for a in add if a.split("=", 1)[0] == run]
    for path in sorted(paths, key=os.path.basename):
        recs += [json.loads(line) for line in open(path) if line.strip()]
    return recs


def rows_for(results, exclude=(), add=()):
    rows = []
    for run in RUNS:
        recs = load(results, run, exclude, add)
        if not recs:
            raise SystemExit(f"no records in {results}/{run}")
        attempted = collections.defaultdict(set)
        for r in recs:
            attempted[(r["model"], kernel_set(r["kernel"]))].add((r["kernel"], r["level"], r["repeat"]))
        cells = trajectories(recs)
        groups = collections.defaultdict(list)
        for c in cells.values():
            groups[(c[0]["model"], kernel_set(c[0]["kernel"]))].append(c)
        for (label, kset) in sorted(attempted):
            exp = expected_cells(run, label, kset)
            stray = attempted[(label, kset)] - exp
            if stray:
                raise SystemExit(f"{run} {label} {kset}: {len(stray)} cells outside the design, e.g. {sorted(stray)[:3]}")
            mine = groups[(label, kset)]
            answered = [c for c in mine if c[0]["stage"] != "no_answer"]
            done = {(c[0]["kernel"], c[0]["level"], c[0]["repeat"]) for c in answered}
            na_k = collections.Counter(k for k, _, _ in exp - done)
            kinds = collections.Counter(classify(c) for c in mine)
            first = sum(c[0]["stage"] == "pass" for c in answered)
            final = sum(c[-1]["stage"] == "pass" for c in answered)
            dl = level_effect(answered)
            model, _ = split_variant(label)
            cohort = ""
            if (run, label) in TAB_PASS and kset == "textbook":
                cohort = "textbook-21"
            elif FULL_COHORT.get(run) == kset:
                cohort = f"{kset}-16"
            elif run in ("desc_viac", "desc_plan", "desc_refplan") and MODELS[model][1]:
                cohort = "open-weight-7"
            rows.append({
                "run": run, "variant": label, "kernel_set": kset, "model_id": model,
                "display_name": TAB_NAMES.get(label, display(label)), "open_weight": int(MODELS[model][1]),
                "reasoning": reasoning(label), "cohort": cohort,
                "cells_expected": len(exp), "attempted": len(attempted[(label, kset)]), "answered": len(answered),
                "no_answer": len(exp) - len(answered), "interrupted": kinds["interrupted"],
                "pass_first_try": first, "pass_after_repair": final,
                "pass_first_try_pct": pct(first, len(answered)), "pass_after_repair_pct": pct(final, len(answered)),
                "delta_L3_L0_first_try_pts": None if dl is None else round(dl),
                "no_answer_by_kernel": ";".join(f"{k}:{n}" for k, n in sorted(na_k.items())),
            })
    return rows


def check_tab(rows, tex):
    text = open(tex).read()
    body = text.split(r"\label{tab:pass}")[1].split(r"\bottomrule")[0].split(r"\midrule")[1]
    paper = {}
    for line in body.strip().splitlines():
        cols = [c.strip() for c in line.rstrip("\\ ").split("&")]
        paper[cols[0]] = (int(cols[1]), int(cols[2]), int(re.sub(r"[^\d+-]", "", cols[3].replace("$", ""))))
    ours = {r["display_name"]: (r["pass_first_try_pct"], r["pass_after_repair_pct"], r["delta_L3_L0_first_try_pts"])
            for r in rows if r["cohort"] == "textbook-21"}
    # the paper's spelling of a few names
    alias = {"MiMo-V2.6-Pro-RL (no reasoning)": "MiMo-V2.6-Pro-RL (no reasoning)",
             "Nemotron-3-Ultra (no reasoning)": "Nemotron-3-Ultra (no reasoning)"}
    bad = 0
    for name, want in paper.items():
        got = ours.get(alias.get(name, name))
        ok = got == want
        bad += not ok
        print(f"{'ok  ' if ok else 'DIFF'} {name:40s} paper {want} manifest {got}")
    missing = set(ours) - set(paper)
    for m in sorted(missing):
        print(f"DIFF {m}: in the manifest's textbook cohort but not in tab:pass")
    bad += len(missing)
    print(f"tab:pass: {len(paper)} rows, {bad} differences")
    return bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--results", required=True, help="directory holding desc_full, desc_claude, ... (the freeze)")
    ap.add_argument("--out", help="CSV file (default: stdout)")
    ap.add_argument("--check-tab", help="LaTeX file with tab:pass to compare against")
    ap.add_argument("--exclude", nargs="*", default=[], help="shard files to leave out, as run/shard.jsonl")
    ap.add_argument("--add", nargs="*", default=[], help="extra shard files, as run=path")
    args = ap.parse_args()
    rows = rows_for(args.results, set(args.exclude), args.add)
    out = open(args.out, "w", newline="") if args.out else sys.stdout
    w = csv.DictWriter(out, fieldnames=list(rows[0]))
    w.writeheader()
    w.writerows(rows)
    if args.out:
        out.close()
    if args.check_tab:
        sys.exit(1 if check_tab(rows, args.check_tab) else 0)


if __name__ == "__main__":
    main()
