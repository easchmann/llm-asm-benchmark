#!/usr/bin/env python3
# Failure categories from the labels in results/error_analysis (rule labels and judge verdicts as stored there):
# failed attempts per cell (per_cell.md), per category without and with plans (plan.md), category shares per model
# (shares.md), and the shares, repair transitions and bootstrap intervals in report.md. Repair transitions read the
# frozen run records.
# usage: python3 scripts/failure_categories.py [--out results/analysis/failures]
# frozen records: FREEZE_DIR (default freeze/ in the repository)

import argparse
import collections
import csv
import glob
import json
import os
import random
import sys
from decimal import Decimal, ROUND_HALF_UP

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
sys.path.insert(0, HERE)
from desc_repair import trajectories  # noqa: E402

CATS = "ABCDEFGX"
CELLS_PER_MODEL = 96          # 24 kernels x 4 levels
PLAN_CELLS = 3360             # 7 open-weight models x 96 x 5 repeats, answered in all three runs
OW = [("Qwen3.8-27B", "Qwen/Qwen3.8-27B@reasoning-none"), ("DeepSeek-V4-Flash", "deepseek-ai/DeepSeek-V4-Flash"),
      ("GLM-5.3-Flash", "zai-org/GLM-5.3-Flash"), ("Kimi-K3", "moonshotai/Kimi-K3"),
      ("Kimi-K3.1-Pro", "moonshotai/Kimi-K3.1-Pro"), ("Nemotron-3-Ultra", "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B"),
      ("MiMo-V2.6-Pro-RL", "XiaomiMiMo/MiMo-V2.6-Pro-RL")]
CL = [("Claude Haiku 4.5, no thinking", "claude-haiku-4-5-20251001@thinking-off"),
      ("Claude Haiku 4.5, thinking", "claude-haiku-4-5-20251001@thinking-on"),
      ("Claude Sonnet 5, no thinking", "claude-sonnet-5@thinking-off"),
      ("Claude Opus 5, no thinking", "claude-opus-5@thinking-off"),
      ("Claude Sonnet 5, thinking", "claude-sonnet-5@thinking-on"),
      ("Claude Sonnet 5.5, thinking", "claude-sonnet-5-5@thinking-on"),
      ("Claude Haiku 5.5, thinking", "claude-haiku-5-5@thinking-on"),
      ("Claude Opus 5.5, thinking", "claude-opus-5-5@thinking-on"),
      ("Claude Opus 5, thinking", "claude-opus-5@thinking-on")]
PLAN_RUNS = ["desc_full", "desc_plan", "desc_refplan"]


def half_up(x, q):
    return str(Decimal(repr(float(x))).quantize(Decimal(q), ROUND_HALF_UP))


def load_labels():
    rows = []
    for s, p in [("open", "error_analysis/failures.csv"), ("open", "error_analysis/new/failures.csv"),
                 ("claude", "error_analysis/claude/failures.csv")]:
        for r in csv.DictReader(open(os.path.join(REPO, "results", p))):
            r["set"] = s
            rows.append(r)
    return rows


def share(rows, cats):
    return 100 * sum(r["category"] in cats for r in rows) / len(rows) if rows else float("nan")


def percell(L):
    def line(name, rs):
        c = collections.Counter(r["category"] for r in rs)
        return (f"| {name} | {len(rs)} | {half_up(len(rs) / CELLS_PER_MODEL, '0.01')} | "
                + " | ".join(half_up(c[k] / CELLS_PER_MODEL, "0.01") for k in CATS) + " |")
    out = ["# Failed attempts per cell", "",
           f"Failed attempts (all rounds) per model and run, and per cell ({CELLS_PER_MODEL} cells: 24 kernels x 4 levels), "
           "in total and per category. Half-up rounding.", "",
           "| model | failed attempts | per cell | " + " | ".join(CATS) + " |", "|---|---|---|" + "---|" * len(CATS)]
    for name, m in OW:
        for suffix, run in [("", "desc_full"), (" + own plan", "desc_plan"), (" + teacher plan", "desc_refplan")]:
            out.append(line(name + suffix, [r for r in L if r["run"] == run and r["model"] == m]))
    for name, m in CL:
        out.append(line(name, [r for r in L if r["run"] == "desc_claude" and r["model"] == m]))
    return "\n".join(out) + "\n"


def planfail(L):
    names = {"A": "A assembler", "B": "B linker", "C": "C calling convention", "D": "D instruction",
             "E": "E remainder, small n", "F": "F algorithm", "X": "X incomplete"}
    st = {}
    for run in PLAN_RUNS:
        rs = [r for r in L if r["set"] == "open" and r["run"] == run]
        first = [r for r in rs if r["attempt"] == "0"]
        st[run] = (collections.Counter(r["category"] for r in first), collections.Counter(r["category"] for r in rs),
                   len(first), len(rs))
    p = lambda n: half_up(100 * n / PLAN_CELLS, "0.1")
    out = ["# Failures by category without a plan, with the model's own plan and with the teacher plan", "",
           f"Failed attempts per 100 cells ({PLAN_CELLS} cells: 7 open-weight models x 96 x 5 repeats), "
           "first try / all rounds. Half-up rounding.", "",
           "| category | " + " | ".join(PLAN_RUNS) + " |", "|---|---|---|---|"]
    out += [f"| {names[k]} | " + " | ".join(f"{p(st[run][0][k])} / {p(st[run][1][k])}" for run in PLAN_RUNS) + " |"
            for k in "ABCDEFX"]
    out += ["| all | " + " | ".join(f"{p(st[run][2])} / {p(st[run][3])}" for run in PLAN_RUNS) + " |"]
    return "\n".join(out) + "\n"


def shares(L):
    legend = {"A": "A assembler", "B": "B link", "C": "C ABI", "D": "D semantics", "E": "E tails",
              "F": "F algorithm", "X": "X no code"}
    out = ["# Share of each category among a model's failed attempts, no plan and teacher plan", "",
           "Percent of the failed attempts (all rounds) of the model in the run.", "",
           "| model | run | failed attempts | " + " | ".join(legend[k] for k in "ABCDEFX") + " |",
           "|---|---|---|" + "---|" * 7]
    for name, m in [OW[0], OW[1], OW[2], OW[3], OW[5], OW[6], OW[4]]:
        for run in ("desc_full", "desc_refplan"):
            rs = [r for r in L if r["run"] == run and r["model"] == m]
            out.append(f"| {name} | {run} | {len(rs)} | " + " | ".join(f"{round(share(rs, k), 4):g}" for k in "ABCDEFX") + " |")
    return "\n".join(out) + "\n"


def transitions(L, freeze, runs):
    cat = {(r["run"], r["tag"]): r["category"] for r in L}
    m = collections.defaultdict(collections.Counter)
    for run in runs:
        recs = [json.loads(l) for f in sorted(glob.glob(os.path.join(freeze, "results", run, "calls", "*.jsonl")))
                for l in open(f)]
        for cell, rounds in trajectories(recs).items():
            for a, b in zip(rounds, rounds[1:]):
                if a["stage"] in ("pass", "no_answer") or b["stage"] == "no_answer":
                    continue
                frm = cat.get((run, f"{cell}.r{a['round']}"))
                to = "pass" if b["stage"] == "pass" else cat.get((run, f"{cell}.r{b['round']}"))
                if frm and to:
                    m[frm][to] += 1
    return m


def bootstrap(rows, stat, n=2000, seed=0):
    kernels = sorted({r["kernel"] for r in rows})
    by = {k: [r for r in rows if r["kernel"] == k] for k in kernels}
    rng = random.Random(seed)
    reps = sorted(stat([r for k in rng.choices(kernels, k=len(kernels)) for r in by[k]]) for _ in range(n))
    return reps[int(0.025 * n)], reps[int(0.975 * n) - 1]   # 2.5% cut from each tail


def report(L, freeze):
    p = lambda x: half_up(x, "1")
    lines = ["# Failure categories", "",
             "Labels: results/error_analysis/{,new/,claude/}failures.csv. Shares in %, half-up rounding.", ""]
    ow_full = [r for r in L if r["set"] == "open" and r["run"] == "desc_full"]
    c = collections.Counter(r["category"] for r in ow_full)
    lines.append(f"## Open-weight models, no plan: {len(ow_full)} failed attempts")
    lines.append(", ".join(f"{k} {c[k]} ({p(100 * c[k] / len(ow_full))}%)" for k in CATS if c[k]))
    target = lambda rs: share(rs, "ACD")
    algo = lambda rs: share(rs, "F")
    def per_model(f):
        return lambda rs: (lambda g: sum(f(x) for x in g) / len(g))(
            [x for x in ([r for r in rs if r["model"] == m] for _, m in OW) if x])
    for name, f in [("A+C+D pooled", target), ("F pooled", algo),
                    ("A+C+D, models weighted equally", per_model(target)), ("F, models weighted equally", per_model(algo))]:
        lo, hi = bootstrap(ow_full, f)
        lines.append(f"- {name}: {p(f(ow_full))} [{p(lo)}, {p(hi)}] (kernel bootstrap, 2000 resamples, seed 0, percentile)")
    lines += ["", "## Per model, no plan (share of the model's failed attempts)", ""]
    for name, m in OW:
        rs = [r for r in ow_full if r["model"] == m]
        cm = collections.Counter(r["category"] for r in rs)
        first = [r for r in rs if r["attempt"] == "0"]
        lines.append(f"- {name} ({len(rs)}): " + ", ".join(f"{k} {p(100 * cm[k] / len(rs))}%" for k in CATS if cm[k])
                     + f"; first-try share of C {p(share(first, 'C'))}%")
    cl = [r for r in L if r["run"] == "desc_claude"]
    cc = collections.Counter(r["category"] for r in cl)
    lines += ["", f"## Claude variants: {len(cl)} failed attempts, C {cc['C']} ({p(100 * cc['C'] / len(cl))}%)", ""]
    for name, m in CL:
        rs = [r for r in cl if r["model"] == m]
        d = [r for r in rs if r["category"] == "D"]
        first = [r for r in rs if r["attempt"] == "0"]
        lines.append(f"- {name}: D {len(d)}, of these flags_condition {sum(r['subtype'] == 'flags_condition' for r in d)};"
                     f" first-try share of C {p(share(first, 'C'))}%; C per cell {half_up(sum(r['category'] == 'C' for r in rs) / CELLS_PER_MODEL, '0.1')}")
    nem = [r for r in ow_full if "Nemotron" in r["model"] and r["category"] == "D"]
    lines.append(f"- Nemotron-3-Ultra: D {len(nem)}, of these flags_condition "
                 f"{sum(r['subtype'] == 'flags_condition' for r in nem)}")
    judged = [r for r in L if r["source"] == "judge"]
    j_first4 = [r for r in L if r["source"] == "judge" and r["run"] in PLAN_RUNS and r["model"] in
                {m for _, m in OW[:4]}]
    lines += ["", "## Judge verdicts", "",
              f"- open-weight: {sum(r['set'] == 'open' for r in judged)} of {sum(r['set'] == 'open' for r in L)} failed attempts;"
              f" Claude: {sum(r['set'] == 'claude' for r in judged)} of {sum(r['set'] == 'claude' for r in L)}",
              f"- four models judged first: {len(j_first4)} verdicts, D {p(share(j_first4, 'D'))}%",
              f"- all {len(judged)} verdicts: D {p(share(judged, 'D'))}%"]
    lines += ["", "## Plan: assembler errors without Qwen3.8-27B", ""]
    for run in ("desc_full", "desc_refplan"):
        rs = [r for r in L if r["set"] == "open" and r["run"] == run]
        nq = [r for r in rs if "Qwen" not in r["model"]]
        q = [r for r in rs if "Qwen" in r["model"]]
        lines.append(f"- {run}: A share {p(share(rs, 'A'))}%, without Qwen {p(share(nq, 'A'))}%; A per 100 cells:"
                     f" Qwen {half_up(100 * sum(r['category'] == 'A' for r in q) / 480, '0.1')},"
                     f" others {half_up(100 * sum(r['category'] == 'A' for r in nq) / (PLAN_CELLS - 480), '0.1')}")
    lines += ["", "## Repair transitions, open-weight models, no plan (attempt k -> k+1)", "",
              "| from | n | pass in next round | same category |", "|---|---|---|---|"]
    m = transitions([r for r in L if r["set"] == "open"], freeze, ["desc_full"])
    for k in CATS:
        n = sum(m[k].values())
        if n:
            lines.append(f"| {k} | {n} | {p(100 * m[k]['pass'] / n)}% | {p(100 * m[k][k] / n)}% |")
    return "\n".join(lines) + "\n"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(REPO, "results", "analysis", "failures"))
    args = ap.parse_args()
    freeze = os.environ.get("FREEZE_DIR", os.path.join(REPO, "freeze"))
    L = load_labels()
    os.makedirs(args.out, exist_ok=True)
    for name, text in [("per_cell.md", percell(L)), ("plan.md", planfail(L)), ("shares.md", shares(L)),
                       ("report.md", report(L, freeze))]:
        with open(os.path.join(args.out, name), "w") as f:
            f.write(text)
    print(open(os.path.join(args.out, "report.md")).read())


if __name__ == "__main__":
    main()
