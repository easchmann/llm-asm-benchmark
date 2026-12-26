#!/usr/bin/env python3
"""Failure counts per run, model and category from the frozen records and the labels on main (no model calls).

Rules
- Failed attempts are the records of each cell's final attempt (finished last by the time field, see
  desc_repair.trajectories) whose stage is neither pass nor no_answer. "First try" = round 0 of a cell; "all attempts" =
  every round, as in data/labels.
- Sets (as in data/labels): main = desc_full, desc_plan, desc_refplan of Qwen3.8-27B (no reasoning),
  DeepSeek-V4-Flash, Kimi-K3, GLM-5.3-Flash; new = the same runs for Nemotron-3-Ultra, MiMo-V2.6-Pro-RL, Kimi-K3.1-Pro;
  claude = desc_claude (all models in it).
- Each failed attempt gets the category of the label file of its set (failures.csv: rule label, or judge verdict made
  before the re-judge), looked up by (run, tag = cell.r<round>). An attempt without a label, or whose labelled stage
  differs from the frozen record, is counted under "unlabelled" / "stage differs" and listed in unlabelled.csv.
  Labelled attempts that no failed attempt of the frozen records matches are counted in the check table.
- Kappa: hand labels (labels.csv) against the judge verdict for the same attempt (validation_sample.csv gives the
  attempt of each id; judge.jsonl the verdict). Only ids whose label source is "judge" are used, as in agreement.md.
  Raw agreement, Cohen's kappa; hand labels with no category are left out; the second figure leaves out unsure labels.

usage: python3 scripts/analyze/failure_counts.py [--labels data/labels] [--tables results/labels] [--out DIR]
"""

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import collections
import csv
import json
import os

from desc_repair import trajectories
from ea_tables import kappa
from gen_desc import load_records
from paths import FREEZE, LABELS, RESULTS

SETS = {
    "main": (["desc_full", "desc_plan", "desc_refplan"], "failures.csv",
             {"Qwen/Qwen3.8-27B@reasoning-none", "deepseek-ai/DeepSeek-V4-Flash", "moonshotai/Kimi-K3",
              "zai-org/GLM-5.3-Flash"}),
    "new": (["desc_full", "desc_plan", "desc_refplan"], "new/failures.csv",
            {"nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B", "XiaomiMiMo/MiMo-V2.6-Pro-RL", "moonshotai/Kimi-K3.1-Pro"}),
    "claude": (["desc_claude"], "claude/failures.csv", None),
}
CATEGORIES = "ABCDEFGX"


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--freeze", default=os.path.dirname(FREEZE))
    p.add_argument("--labels", default=LABELS, help="rule labels, judge verdicts and hand labels (data/labels)")
    p.add_argument("--tables", default=os.path.join(RESULTS, "labels"), help="failures.csv of each set (ea_tables.py)")
    p.add_argument("--out", default=os.path.join(RESULTS, "correctness", "failure_counts"))
    args = p.parse_args()
    os.makedirs(args.out, exist_ok=True)

    long_rows, unlabelled, check, orphans = [], [], [], []
    for name, (runs, label_file, models) in SETS.items():
        labels = {}
        for r in csv.DictReader(open(os.path.join(args.tables, label_file))):
            labels[r["run"], r["tag"]] = r
        used = set()
        for run in runs:
            for cell, rounds in sorted(trajectories(load_records(os.path.join(args.freeze, "results", run))).items()):
                if models is not None and rounds[0]["model"] not in models:
                    continue
                for r in rounds:
                    if r["stage"] in ("pass", "no_answer"):
                        continue
                    tag = f"{cell}.r{r['round']}"
                    lab = labels.get((run, tag))
                    used.add((run, tag))
                    if lab is None or lab["stage"] != r["stage"]:
                        unlabelled.append({"set": name, "run": run, "tag": tag, "stage": r["stage"],
                                           "label_stage": lab["stage"] if lab else "", "problem":
                                           "no label" if lab is None else "stage differs"})
                        cat, source = "unlabelled", ""
                    else:
                        cat, source = lab["category"], lab["source"]
                    long_rows.append({"set": name, "run": run, "model": r["model"], "kernel": r["kernel"],
                                      "level": r["level"], "repeat": r["repeat"], "round": r["round"],
                                      "first_try": int(r["round"] == 0), "stage": r["stage"], "category": cat,
                                      "source": source})
        extra = [k for k in labels if k not in used]
        orphans += [{"set": name, "run": k[0], "tag": k[1], "label_stage": labels[k]["stage"],
                     "label_category": labels[k]["category"], "label_source": labels[k]["source"]} for k in extra]
        check.append((name, len(labels), len(used), len(extra)))
        print(name, "labels", len(labels), "frozen failed attempts", len(used) + 0, "labels without attempt", len(extra))

    with open(os.path.join(args.out, "failed_attempts.csv"), "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(long_rows[0]))
        w.writeheader()
        w.writerows(long_rows)
    with open(os.path.join(args.out, "unlabelled.csv"), "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["set", "run", "tag", "stage", "label_stage", "problem"])
        w.writeheader()
        w.writerows(unlabelled)

    with open(os.path.join(args.out, "labels_without_attempt.csv"), "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["set", "run", "tag", "label_stage", "label_category", "label_source"])
        w.writeheader()
        w.writerows(orphans)

    cats = list(CATEGORIES) + ["unlabelled"]
    with open(os.path.join(args.out, "failure_counts.md"), "w") as out:
        out.write("# Failure counts per run, model and category\n\nFailed attempts of the final attempt of each cell, "
                  "category from the labels on main (before the re-judge). First try = round 0; all attempts = every "
                  "round. Cells in a row: count.\n\n")
        out.write("## Labels against the frozen records\n\n| set | labels | failed attempts in the frozen records | "
                  "labels without such an attempt |\n|---|---|---|---|\n")
        for name, nl, nu, ne in check:
            out.write(f"| {name} | {nl} | {nu} | {ne} |\n")
        for name in SETS:
            for first in (True, False):
                rows = [r for r in long_rows if r["set"] == name and (not first or r["first_try"])]
                out.write(f"\n## {name}: {'first try (round 0)' if first else 'all attempts'}\n\n")
                out.write("| run | model | n | " + " | ".join(cats) + " |\n|" + "---|" * (len(cats) + 3) + "\n")
                groups = collections.defaultdict(collections.Counter)
                for r in rows:
                    groups[r["run"], r["model"]][r["category"]] += 1
                    groups[r["run"], "(all models)"][r["category"]] += 1
                for (run, model), g in sorted(groups.items()):
                    out.write(f"| {run} | {model} | {sum(g.values())} | " + " | ".join(str(g[c]) for c in cats) + " |\n")
    with open(os.path.join(args.out, "failure_counts.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["set", "run", "model", "scope", "category", "count"])
        groups = collections.Counter()
        for r in long_rows:
            for scope in (["all_attempts"] + (["first_try"] if r["first_try"] else [])):
                groups[r["set"], r["run"], r["model"], scope, r["category"]] += 1
        for k, v in sorted(groups.items()):
            w.writerow([*k, v])

    # kappa of the hand labels against the judge
    sample = {r["id"]: r for r in csv.DictReader(open(os.path.join(args.labels, "validation_sample.csv")))}
    hand = {r["id"]: r for r in csv.DictReader(open(os.path.join(args.labels, "labels.csv")))}
    judge = {}
    for fn in ("judge.jsonl", "claude/judge.jsonl", "new/judge.jsonl"):
        for line in open(os.path.join(args.labels, fn)):
            r = json.loads(line)
            judge[r["run"], r["tag"]] = r
    pairs = []
    for i, h in hand.items():
        s = sample.get(i)
        if not s or s["source"] != "judge" or not h["category"]:
            continue
        j = judge.get((s["run"], s["tag"]))
        pairs.append((h["category"], j["category"] if j else None, s["category"], h["unsure"] == "1", i))
    have = [p for p in pairs if p[1]]
    sure = [p for p in have if not p[3]]
    with open(os.path.join(args.out, "kappa.md"), "w") as f:
        f.write("# Hand labels against the judge (labels.csv, judge verdicts before the re-judge)\n\n")
        f.write(f"{len(hand)} hand-labelled ids, {len(pairs)} of them judge-sourced with a category; "
                f"{len(pairs) - len(have)} without a judge.jsonl verdict.\n\n")
        for lab, ps in (("all", have), ("without unsure", sure)):
            k = kappa([(a, b) for a, b, *_ in ps])
            acc = sum(a == b for a, b, *_ in ps) / len(ps)
            f.write(f"- {lab}: n={len(ps)}, raw agreement {100 * acc:.0f}%, kappa {k:.2f}\n")
        diff = [p for p in have if p[1] != p[2]]
        f.write(f"\nJudge category in judge.jsonl differs from the one in validation_sample.csv for {len(diff)} ids"
                + (": " + ", ".join(p[4] for p in diff) if diff else "") + ".\n")
    print(open(os.path.join(args.out, "kappa.md")).read())


if __name__ == "__main__":
    main()
