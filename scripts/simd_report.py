#!/usr/bin/env python3
# joins the dynamic SIMD label with the strict endpoint per cell: programs.jsonl, rates.md, per_kernel.md
# usage: python3 scripts/simd_report.py --endpoint strict_endpoint.jsonl --programs programs_in.jsonl --counts counts_large.jsonl --out DIR
# a cell is vectorised if its final program has a dynamic packed share >= 0.5 (counted at --size); the first-try program is the
# final program when the cell passed in round 0; unanswered and failing cells stay in the denominator (480 per variant)
# CI: 95% bootstrap over kernels as paper_plots.sboot (kernels resampled with replacement, 2000 draws, seed 0)

import argparse
import collections
import json
import os
import random

THRESHOLD = 0.5
# (run, variant) of the 21 variants of tab:pass, in the order and with the names of the table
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
    ("desc_thinking", "zai-org/GLM-5.3-Flash@reasoning-none", "GLM-5.3-Flash (``no reasoning'')"),
    ("desc_claude", "claude-sonnet-5@thinking-off", "Claude Sonnet 5 (no thinking)"),
    ("desc_thinking", "deepseek-ai/DeepSeek-V4-Flash@reasoning-medium", "DeepSeek-V4-Flash (reasoning)"),
    ("desc_claude", "claude-haiku-4-5-20251001@thinking-on", "Claude Haiku 4.5"),
    ("desc_full", "zai-org/GLM-5.3-Flash", "GLM-5.3-Flash"),
    ("desc_claude", "claude-haiku-4-5-20251001@thinking-off", "Claude Haiku 4.5 (no thinking)"),
    ("desc_full", "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B", "Nemotron-3-Ultra"),
    ("desc_full", "deepseek-ai/DeepSeek-V4-Flash", "DeepSeek-V4-Flash"),
    ("desc_thinking", "XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none", "MiMo-V2.6-Pro-RL (no reasoning)"),
    ("desc_full", "Qwen/Qwen3.8-27B@reasoning-none", "Qwen3.8-27B"),
    ("desc_thinking", "Qwen/Qwen3.8-27B@reasoning-low", "Qwen3.8-27B (reasoning)"),
    ("desc_thinking", "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none", "Nemotron-3-Ultra (no reasoning)"),
]
STRONGEST = [name for _, _, name in VARIANTS[:5]]


def load(path):
    return [json.loads(l) for l in open(path) if l.strip()]


def boot(cells, column, n=2000, seed=0):
    by = collections.defaultdict(list)
    for c in cells:
        by[c["kernel"]].append(c)
    ks, rng, vals = sorted(by), random.Random(seed), []
    for _ in range(n):
        picked = [c for k in (rng.choice(ks) for _ in ks) for c in by[k]]
        vals.append(sum(c[column] for c in picked) / len(picked))
    vals.sort()
    return vals[int(0.025 * (n - 1))], vals[int(0.975 * (n - 1))]


def rate(cells, column):
    return sum(c[column] for c in cells) / len(cells)


def pct(x):
    return f"{100 * x:.1f}"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--endpoint", required=True)
    ap.add_argument("--programs", required=True)
    ap.add_argument("--counts", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--override", nargs="*", default=[], help="counts that replace rows of --counts without any collected instruction")
    ap.add_argument("--fallback", help="counts at another size, used for programs without a successful count at --size")
    ap.add_argument("--size", default="large")
    a = ap.parse_args()
    counts = {r["key"]: r for r in load(a.counts) if r["size"] == a.size}
    for path in a.override:
        for o in load(path):
            old = counts.get(o["key"])
            if o["size"] == a.size and o["status"] == "ok" and o.get("instructions") and (old is None or old["status"] != "ok" or not old.get("instructions")):
                counts[o["key"]] = o
    if a.fallback:
        for r in load(a.fallback):
            if r["status"] == "ok" and counts.get(r["key"], {}).get("status") != "ok" and r["key"] in counts:
                counts[r["key"]] = {**r, "fallback_size": r["size"]}
    programs = {p["cell"]: p for p in load(a.programs)}
    cells = [r for r in load(a.endpoint) if r["cohort"] == "textbook-21" and r["kernel_set"] == "textbook"]
    names = {(run, v): name for run, v, name in VARIANTS}
    rows = []
    for r in cells:
        row = {k: r[k] for k in ("run", "variant", "model", "kernel", "level", "repeat", "cell", "first", "final", "strict_first", "strict_ok")}
        row["name"] = names[r["run"], r["variant"]]
        p = programs.get(r["cell"])
        c = counts.get(p["key"]) if p else None
        row.update({"hash": c and c.get("hash"), "status": c["status"] if c else None, "packed": None, "scalar": None,
                    "share": None, "width": None, "static_vectorised": None, "vectorised": False, "static_label": False})
        if c and c["status"] == "ok":
            row.update({"packed": c["packed"], "scalar": c["scalar"], "share": c["share"], "width": c["width"],
                        "static_vectorised": c["static_packed"] > 0, "static_ymm": c["static_ymm"] > 0,
                        "vectorised": c["share"] is not None and c["share"] >= THRESHOLD, "static_label": c["static_packed"] > 0})
        row["dyn_first"] = bool(row["strict_first"] and row["vectorised"])
        row["dyn_final"] = bool(row["strict_ok"] and row["vectorised"])
        row["sta_first"] = bool(row["strict_first"] and row["static_label"])
        row["sta_final"] = bool(row["strict_ok"] and row["static_label"])
        row["s_first"], row["s_final"] = int(row["strict_first"]), int(row["strict_ok"])
        rows.append(row)
    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, "programs.jsonl"), "w") as f:
        for r in rows:
            if r["final"]:
                f.write(json.dumps({k: r[k] for k in ("hash", "run", "model", "variant", "kernel", "level", "repeat", "cell", "status",
                                                      "packed", "scalar", "share", "width", "vectorised", "static_label",
                                                      "strict_first", "strict_ok")}) + "\n")
    by = collections.defaultdict(list)
    for r in rows:
        by[r["name"]].append(r)
    out = ["# Strict-correct and vectorised, per variant\n",
           f"Dynamic label: packed share >= {THRESHOLD} of the executed compute instructions of the function, counted at the {a.size} size "
           "(definitions in README.md). Static label: packed arithmetic anywhere in the object file (`simd_profile`). "
           "All rates are percent of the 480 requested cells; unanswered and failing cells are in the denominator. "
           "95% intervals: bootstrap over the 24 kernels (2000 draws, seed 0). first = first try, repair = after repair.\n",
           "| variant | strict first | strict repair | strict & vectorised first | strict & vectorised repair | strict & static first | strict & static repair |",
           "|---|---|---|---|---|---|---|"]
    latex, latex_ci = [], []
    for run, v, name in VARIANTS:
        cs = by[name]
        assert len(cs) == 480, (name, len(cs))
        cells_ci = {}
        for col in ("s_first", "s_final", "dyn_first", "dyn_final", "sta_first", "sta_final"):
            cells_ci[col] = (rate(cs, col), *boot(cs, col))
        fmt = lambda t: f"{pct(t[0])} [{pct(t[1])}, {pct(t[2])}]"
        out.append(f"| {name} | " + " | ".join(fmt(cells_ci[c]) for c in ("s_first", "s_final", "dyn_first", "dyn_final", "sta_first", "sta_final")) + " |")
        latex.append(f"{name} & {100 * cells_ci['dyn_first'][0]:.0f}/{100 * cells_ci['dyn_final'][0]:.0f} \\\\")
        latex_ci.append(f"{name} & {100 * cells_ci['dyn_first'][0]:.0f} [{100 * cells_ci['dyn_first'][1]:.0f}, {100 * cells_ci['dyn_first'][2]:.0f}] / "
                        f"{100 * cells_ci['dyn_final'][0]:.0f} [{100 * cells_ci['dyn_final'][1]:.0f}, {100 * cells_ci['dyn_final'][2]:.0f}] \\\\")
    out += ["", "## LaTeX column for tab:pass (strict & vectorised, first try / after repair, dynamic label, percent)", "", "```"] + latex + ["```", "",
            "With intervals:", "", "```"] + latex_ci + ["```", ""]
    passing = [r for r in rows if r["final"]]
    empty = [r["cell"] for r in passing if r["status"] == "ok" and not (counts[programs[r["cell"]]["key"]].get("instructions"))]
    assert not empty, f"{len(empty)} programs counted with no collected instruction, e.g. {empty[:3]}"
    bad = collections.Counter(r["status"] for r in passing if r["status"] != "ok")
    out.append(f"Programs whose count failed (counted as not vectorised): {dict(bad) or 'none'}.\n")
    open(os.path.join(a.out, "rates.md"), "w").write("\n".join(out) + "\n")

    kernels = sorted({r["kernel"] for r in rows})
    lines = ["# Share of passing programs that are vectorised, per kernel\n",
             "Programs = final programs of the 21 variants that are strict-correct (strict_ok); share = dynamic packed share >= 0.5. "
             f"Five strongest = first five rows of tab:pass: {', '.join(STRONGEST)}. static = packed arithmetic anywhere in the object file.\n",
             "| kernel | programs (all) | vectorised % (all) | static % (all) | programs (five) | vectorised % (five) | static % (five) | median share (all) |",
             "|---|---|---|---|---|---|---|---|"]
    for k in kernels:
        ok = [r for r in rows if r["kernel"] == k and r["strict_ok"]]
        top = [r for r in ok if r["name"] in STRONGEST]
        med = sorted(r["share"] or 0 for r in ok)
        f = lambda xs, col: f"{100 * sum(r[col] for r in xs) / len(xs):.0f}" if xs else "-"
        lines.append(f"| {k} | {len(ok)} | {f(ok, 'vectorised')} | {f(ok, 'static_label')} | {len(top)} | {f(top, 'vectorised')} | "
                     f"{f(top, 'static_label')} | {med[len(med) // 2]:.2f} |" if ok else f"| {k} | 0 | - | - | 0 | - | - | - |")
    open(os.path.join(a.out, "per_kernel.md"), "w").write("\n".join(lines) + "\n")
    print("\n".join(out[:30]))


if __name__ == "__main__":
    main()
