#!/usr/bin/env python3
# merge rule and judge results into failures.csv; write summary.md (by run/model/level/kernel category,
# assembler subtypes, repair transitions, desc_full vs desc_refplan); agreement.md is written by ea_label.py agree
# once every pending attempt has a verdict, all counts are exact; until then judged attempts come from a sample of
# whole cells (judge_sample.tsv) and are weighted up to all pending attempts of their run, so they are estimates.
# with every attempt judged it also writes sampled_vs_full.md (sample-weighted estimate vs exact shares)
# usage: python3 scripts/analyze/ea_tables.py

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import collections
import contextlib
import csv
import json
import math
import os

from ea_common import CATEGORIES, LAB, OUT, RUNS, cells as run_cells
from ea_rules import FIELDS
from md import heading, table


def cell_of(tag):
    return tag.rsplit(".r", 1)[0]


def merge(sampled=False):
    judged = {}
    if os.path.exists(os.path.join(LAB, "judge.jsonl")):
        for line in open(os.path.join(LAB, "judge.jsonl")):
            r = json.loads(line)
            judged[r["run"], r["tag"]] = r
    path = os.path.join(LAB, "judge_sample.tsv")
    sample = {tuple(l.split("\t")) for l in open(path).read().splitlines()} if os.path.exists(path) else set()
    rows = list(csv.DictReader(open(os.path.join(LAB, "rules.csv"))))
    pending = collections.Counter(r["run"] for r in rows if r["source"] == "pending")
    done = collections.Counter(r for r, t in judged if (r, t) in sample)
    full = not sampled and all((r["run"], r["tag"]) in judged for r in rows if r["source"] == "pending")
    for r in rows:
        r["weight"] = 1.0
        if r["source"] != "pending":
            continue
        j = judged.get((r["run"], r["tag"]))
        if not full:
            r["weight"] = pending[r["run"]] / done[r["run"]] if j and (r["run"], r["tag"]) in sample else 0.0
        if j:
            r.update(category=j["category"], subtype=j["subtype"], evidence=j["evidence"], source="judge",
                     secondary=",".join(sorted(set(filter(None, (r["secondary"] + "," + j["secondary"]).split(","))))))
    if sampled:
        return rows
    with open(os.path.join(OUT, "failures.csv"), "w", newline="") as f:
        w = csv.DictWriter(f, FIELDS + ["weight"])
        w.writeheader()
        w.writerows(rows)
    return rows, sample, full


def pct(n, total):
    return f"{n:.0f} ({100 * n / total:.0f}%)" if total else "0"


def by(rows, key, title):
    heading(title)
    groups = collections.defaultdict(collections.Counter)
    for r in rows:
        groups[key(r)][r["category"]] += r["weight"]
    cats = [c for c in CATEGORIES if any(g[c] for g in groups.values())]
    table([title.split(" by ")[-1], "n"] + cats,
          [[k, f"{sum(g.values()):.0f}"] + [pct(g[c], sum(g.values())) for c in cats] for k, g in sorted(groups.items())])


def per_cell(rows):
    heading("Failed attempts per cell (kernel x level, all repeats and repair rounds) by run and model")
    cells = collections.defaultdict(set)
    for run, run_dir in RUNS.items():
        for rounds in run_cells(run_dir).values():
            cells[run, rounds[0]["model"]].add((rounds[0]["kernel"], rounds[0]["level"]))
    groups = collections.defaultdict(collections.Counter)
    for r in rows:
        groups[r["run"], r["model"]][r["category"]] += r["weight"]
    cats = [c for c in CATEGORIES if any(g[c] for g in groups.values())]
    table(["run and model", "cells", "failed", "per cell"] + cats,
          [[k, len(cells[k]), f"{sum(g.values()):.0f}", f"{sum(g.values()) / len(cells[k]):.2f}"] +
           [f"{g[c] / len(cells[k]):.2f}" for c in cats]
           for k, g in sorted(groups.items(), key=lambda kg: -sum(kg[1].values()) / len(cells[kg[0]]))])


def judged_full(rows):
    heading("Judged categories among all pending attempts (exact shares)")
    print("Pending attempts are the test failures the rules could not classify. Blind: verdicts given without seeing "
          "the model or run" + ("; the earlier sample verdicts were not blind" if os.path.exists(os.path.join(LAB, "judge_sample.tsv")) else "") + ".\n")
    blind = {(j["run"], j["tag"]): j.get("blind", False) for j in map(json.loads, open(os.path.join(LAB, "judge.jsonl")))}
    out = []
    for run in RUNS:
        sel = [r for r in rows if r["run"] == run and r["source"] == "judge"]
        c = collections.Counter(r["category"] for r in sel)
        out.append([run, len(sel), sum(blind[run, r["tag"]] for r in sel)] + [pct(c[cat], len(sel)) for cat in "CDEFGX"])
    table(["run", "judged", "blind", "C", "D", "E", "F", "G", "X"], out)


def judged_ci(rows, sample):
    heading("Judged categories within the sample of pending attempts (share, 95% interval)")
    print("Pending attempts are the test failures the rules could not classify. Intervals treat attempts as "
          "independent; attempts of one cell are correlated, so they are somewhat too narrow.\n")
    out = []
    for run in RUNS:
        sel = [r for r in rows if r["run"] == run and r["source"] == "judge" and (r["run"], r["tag"]) in sample]
        n = len(sel)
        c = collections.Counter(r["category"] for r in sel)
        row = [run, n]
        for cat in "CDEFG":
            p = c[cat] / n if n else 0
            h = 1.96 * math.sqrt(p * (1 - p) / n) if n else 0
            row.append(f"{100 * p:.0f}% ({100 * max(0, p - h):.0f}-{100 * min(1, p + h):.0f})")
        out.append(row)
    table(["run", "judged", "C", "D", "E", "F", "G"], out)


def subtypes(rows, cat, key, title):
    heading(title)
    groups = collections.defaultdict(collections.Counter)
    for r in rows:
        if r["category"] == cat:
            groups[key(r)][r["subtype"]] += r["weight"]
    subs = sorted({s for g in groups.values() for s in g})
    table(["", "n"] + subs, [[k, f"{sum(g.values()):.0f}"] + [pct(g[s], sum(g.values())) for s in subs]
                             for k, g in sorted(groups.items())])


def transitions(rows, sample, full):
    heading("Repair transitions: category at attempt k (rows) -> attempt k+1 (columns), weighted cells")
    cat = {(r["run"], r["tag"]): r["category"] for r in rows}
    src = {(r["run"], r["tag"]): r["source"] for r in rows}
    sampled = {(run, cell_of(t)) for run, t in sample}
    open_cells = collections.Counter(run for run, c in {(r["run"], cell_of(r["tag"])) for r in rows if r["source"] in ("pending", "judge")})
    m = collections.defaultdict(collections.Counter)
    for run, run_dir in RUNS.items():
        n_sampled = sum(1 for s in sampled if s[0] == run)
        for cell, rounds in run_cells(run_dir).items():
            tags = [f"{cell}.r{r['round']}" for r in rounds]
            has_pending = any(src.get((run, t)) in ("pending", "judge") for t in tags)
            w = (open_cells[run] / n_sampled if (run, cell) in sampled else 0) if has_pending and not full else 1
            if not w:
                continue
            for a, b in zip(rounds, rounds[1:]):
                if a["stage"] in ("pass", "no_answer") or b["stage"] == "no_answer":
                    continue
                to = "pass" if b["stage"] == "pass" else cat[run, f"{cell}.r{b['round']}"]
                frm = cat[run, f"{cell}.r{a['round']}"]
                if frm and to:
                    m[frm][to] += w
    cols = [c for c in CATEGORIES + ["pass"] if any(r[c] for r in m.values())]
    table(["from \\ to", "n"] + cols + ["fixed", "same category"],
          [[k, f"{sum(g.values()):.0f}"] + [f"{g[c]:.0f}" for c in cols] +
           [pct(g["pass"], sum(g.values())), pct(g[k], sum(g.values()))] for k, g in sorted(m.items())])


def plan_effect(rows, full):
    heading("desc_full vs desc_plan vs desc_refplan on matched cells (same model, kernel, level, repeat)")
    cells = {run: {c for c, rs in run_cells(d).items() if rs[0]["stage"] != "no_answer"}
             for run, d in RUNS.items()}
    common = set.intersection(*cells.values())
    stats = {}
    for run in RUNS:
        sel = [r for r in rows if r["run"] == run and cell_of(r["tag"]) in common]
        all_, first = collections.Counter(), collections.Counter()
        for r in sel:
            all_[r["category"]] += r["weight"]
            if r["attempt"] == "0":
                first[r["category"]] += r["weight"]
        stats[run] = (all_, first)
    print(f"{len(common)} matched cells. Failed attempts per 100 cells (all attempts / first attempt only)" +
          ("." if full else "; C-G are partly estimated from the judged sample.") + "\n")
    per = lambda n: f"{100 * n / len(common):.1f}"
    table(["category"] + list(RUNS) + ["refplan - full"],
          [[c] + [f"{per(stats[r][0][c])} / {per(stats[r][1][c])}" for r in RUNS] +
           [f"{per(stats['desc_refplan'][0][c] - stats['desc_full'][0][c])} / "
            f"{per(stats['desc_refplan'][1][c] - stats['desc_full'][1][c])}"]
           for c in CATEGORIES if any(stats[r][0][c] for r in RUNS)])


def shares(rows, key):
    out = collections.defaultdict(collections.Counter)
    for r in rows:
        out[r["run"]][key(r)] += r["weight"]
    return {run: {k: v / sum(c.values()) for k, v in c.items()} for run, c in out.items()}


def sampled_vs_full(rows):
    est = merge(sampled=True)
    with open(os.path.join(OUT, "sampled_vs_full.md"), "w") as f, contextlib.redirect_stdout(f):
        print("# Sampled estimate vs exact counts\n\nShare of each run's failed attempts. Sampled: the judged sample "
              "(judge_sample.tsv) weighted up to all pending attempts of its run, using the current verdicts for the "
              "sample attempts; exact: every pending attempt judged. Differences in percentage points.\n")
        for title, key, keep in [("Main category", lambda r: r["category"], lambda k: True),
                                 ("Subtype (C-G, X)", lambda r: f"{r['category']} {r['subtype']}", lambda k: k[0] in "CDEFGX")]:
            heading(title)
            a, b = shares(est, key), shares(rows, key)
            keys = sorted(k for k in set().union(*(set(v) for v in list(a.values()) + list(b.values()))) if keep(k))
            table(["", *[f"{run} {x}" for run in RUNS for x in ("sampled", "exact", "diff")]],
                  [[k] + [v for run in RUNS for v in (f"{100 * a[run].get(k, 0):.1f}", f"{100 * b[run].get(k, 0):.1f}",
                                                       f"{100 * (b[run].get(k, 0) - a[run].get(k, 0)):+.1f}")] for k in keys])
    print(open(os.path.join(OUT, "sampled_vs_full.md")).read()[:3000])


def kappa(pairs):
    n = len(pairs)
    if not n:
        return float("nan")
    po = sum(a == b for a, b in pairs) / n
    ca, cb = collections.Counter(a for a, _ in pairs), collections.Counter(b for _, b in pairs)
    pe = sum(ca[k] * cb[k] for k in ca) / n / n
    return (po - pe) / (1 - pe) if pe < 1 else 1.0


def main():
    os.makedirs(OUT, exist_ok=True)
    rows, sample, full = merge()
    known = [r for r in rows if r["weight"]]
    with open(os.path.join(OUT, "summary.md"), "w") as f, contextlib.redirect_stdout(f):
        print("# Failure classification\n\nOne main category per failed attempt; see prompts/error_rubric.md. " +
              ("A, B, X and the rule-based C/D/E come from the rules; every test failure the rules could not classify "
               "has a judge verdict (C-G, or X incomplete for a visibly unfinished draft), so all counts are exact. " +
               ("The earlier sample verdicts (judge_sample.tsv) were not blind, the rest were judged blind; "
                "sampled_vs_full.md compares the old sample estimate with these counts. " if sample else
                "All verdicts were judged blind. ") if full else
               "A, B, X and the rule-based C/D/E are exact counts. Test failures the rules could not classify were "
               "judged for a random sample of whole cells (judge_sample.tsv) and weighted up to their run, so the "
               "remaining C-G counts are estimates. ") + "Cells: count (share of the row's failed attempts).\n")
        by(known, lambda r: r["run"], "Main category by run")
        judged_full(rows) if full else judged_ci(rows, sample)
        by(known, lambda r: (r["run"], r["model"]), "Main category by run and model")
        per_cell(known)
        by(known, lambda r: (r["run"], r["level"]), "Main category by run and level")
        by(known, lambda r: (r["run"], r["kernel_category"]), "Main category by run and kernel category")
        by(known, lambda r: r["source"], "Main category by source")
        subtypes(known, "A", lambda r: (r["run"], r["model"]), "Assembler errors (A) by subtype, run and model")
        for c in "CDEF":
            subtypes(known, c, lambda r: r["run"], f"{c} by subtype and run")
        transitions(rows, sample, full)
        if {"desc_full", "desc_plan", "desc_refplan"} <= set(RUNS):
            plan_effect(known, full)
    print(open(os.path.join(OUT, "summary.md")).read()[:2500])
    if full and sample:
        sampled_vs_full(rows)


if __name__ == "__main__":
    main()
