#!/usr/bin/env python3
"""Strict endpoint of every requested cell of the frozen runs: one JSON line per cell.

A cell is a (run, variant, kernel set, kernel, level, repeat) of the design of its run (manifest.expected_cells: 5
repeats; the control slices of desc_thinking have 2 levels x 2 repeats). Variants and kernel sets are those with at
least one record in the run; a cell without any record is requested and unanswered.

Fields
  kernel_set, variant (model label incl. @suffix), run, model (id), display_name, cohort, kernel, level, repeat, cell
  state            "answered" if the cell has a complete attempt whose round 0 is not no_answer, else "no answer"
                   (no complete attempt, or round 0 without a reply, or no record at all)
  first            round 0 passes the visible tests (answered cells only)
  final            the last record of the cell's final attempt passes the visible tests. The final attempt is the one
                   that finished last by its time field (desc_repair.trajectories). A repair loop that ended in a
                   gateway error has a last record without an answer and counts as not passing.
  final_round      round of that last record
  final_stage      stage of that last record
  cpp_rescue       the cell's final record failed with a C-preprocessor error and a round that failed with it passes
                   when its '#' comment lines are turned into '//' comments (cpp_recheck.py); information only, such a
                   cell is not strict_ok because its final answer fails the visible tests
  scale            for a final passing answer: "ok" if the status is ok (or ok_slow: exceeded the 120 s timing limit but
                   computes the correct result when run without it, see bench_sizes.py) at both benchmark sizes, else
                   "<size>:<status>[,<size>:<status>]" (bench_sizes.py); null otherwise
  poison           for a final passing answer: "pass" if it passes with poisoned registers, "fail" if it fails
                   that while its control build passes, "control_fail" if its control build fails, "missing" if the
                   recheck has no row; null otherwise (poison_recheck.py)
  heldout          likewise for the held-out tests of heldout_recheck.py: the four main configurations (seeds 1-3 and the
                   misaligned run) must pass; "control_fail" if the rebuilt answer fails the unchanged driver
  heldout_nan_only the answer passes the four main configurations but fails the NaN guard-zone run; reported
                   separately and NOT part of strict_ok
  strict_ok        state answered, final passes the visible tests, scale ok, poison pass and heldout pass. A missing
                   check makes strict_ok false (and is counted in the summary). Unanswered cells are failures.
  strict_first     first and strict_ok (a cell that passes in round 0 has its round-0 answer as its final answer)

summary.md gives, per variant, the strict first-try and after-repair rates over the requested cells and the comparison
with the paper's figure (fig_pass.tex) for the 21 textbook variants.

usage: python3 scripts/strict_endpoint.py --freeze DIR --sizes sizes.jsonl --poison recheck.jsonl
          --heldout heldout.csv --cpp cpp_recheck.jsonl --paper-fig fig_pass.tex --out DIR
"""

import argparse
import collections
import csv
import json
import os
import re

import manifest as M
from cpp_recheck import cpp_failed
from desc_repair import trajectories
from gen_desc import cell_id, load_records
from paths import FREEZE


def read_jsonl(path):
    return [json.loads(l) for l in open(path) if l.strip()]


def paper_rates(path):
    """display name -> (first try %, after repair %) from the pgfplots coordinates of fig_pass.tex"""
    text = open(path).read()
    names = re.search(r"yticklabels=\{(.*?)\}, ymin", text, re.S).group(1)
    names = [n.replace("``", '"').replace("''", '"') for n in re.findall(r"\{([^{}]*)\}", names)]
    out = collections.defaultdict(dict)
    for kind, coords in re.findall(r"\\addplot\[(repaired|firsttry)=\w+, forget plot\] coordinates \{(.*?)\}", text):
        for x, y in re.findall(r"\(([\d.]+),(\d+)\)", coords):
            out[names[int(y)]]["repair" if kind == "repaired" else "first"] = float(x)
    return {n: (v["first"], v["repair"]) for n, v in out.items()}


def norm(name):
    return name.replace("``", '"').replace("''", '"')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--freeze", default=os.path.dirname(FREEZE))
    ap.add_argument("--sizes", required=True)
    ap.add_argument("--poison", nargs="+", required=True)
    ap.add_argument("--heldout", required=True)
    ap.add_argument("--cpp", required=True)
    ap.add_argument("--paper-fig")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)

    sizes = {(r["run"], r["cell"]): r for r in read_jsonl(args.sizes)}
    poison = {}
    for path in args.poison:
        for r in read_jsonl(path):
            poison[r["key"]] = r
    heldout = {(r["run"], r["cell"]): r for r in csv.DictReader(open(args.heldout))}
    cpp = {r["key"]: r for r in read_jsonl(args.cpp)}

    lines, per_variant, missing = [], collections.defaultdict(collections.Counter), collections.Counter()
    for run in M.RUNS:
        records = load_records(os.path.join(args.freeze, "results", run))
        cells = trajectories(records)
        attempted = collections.defaultdict(set)
        for r in records:
            attempted[r["model"], M.kernel_set(r["kernel"])].add(r["model"])
        meta = {}
        for (label, kset) in sorted(attempted):
            model, _ = M.split_variant(label)
            cohort = ""
            if (run, label) in M.TAB_PASS and kset == "textbook":
                cohort = "textbook-21"
            elif M.FULL_COHORT.get(run) == kset:
                cohort = f"{kset}-16"
            elif run in ("desc_viac", "desc_plan", "desc_refplan") and M.MODELS[model][1]:
                cohort = "open-weight-7"
            meta[label, kset] = (model, M.TAB_NAMES.get(label, M.display(label)), cohort)
        for (label, kset), (model, display, cohort) in sorted(meta.items()):
            for kernel, level, repeat in sorted(M.expected_cells(run, label, kset)):
                cell = cell_id(kernel, level, label, repeat)
                rounds = cells.get(cell)
                row = {"kernel_set": kset, "variant": label, "run": run, "model": model, "display_name": display,
                       "cohort": cohort, "kernel": kernel, "level": level, "repeat": repeat, "cell": cell,
                       "state": "no answer", "first": False, "final": False, "final_round": None, "final_stage": None,
                       "cpp_rescue": False, "scale": None, "scale_slow": False, "poison": None, "heldout": None, "heldout_nan_only": False,
                       "strict_ok": False, "strict_first": False}
                if rounds and rounds[0]["stage"] != "no_answer":
                    last = rounds[-1]
                    row.update(state="answered", first=rounds[0]["stage"] == "pass", final=last["stage"] == "pass",
                               final_round=last["round"], final_stage=last["stage"])
                    if last["stage"] != "pass" and cpp_failed(last):
                        hits = [r["round"] for r in rounds if cpp_failed(r)]
                        row["cpp_rescue"] = any(cpp.get(f"{run} {cell}.r{n}", {}).get("stage") == "pass" for n in hits)
                    if row["final"]:
                        s = sizes.get((run, cell))
                        if s is None:
                            row["scale"] = "missing"
                        else:
                            bad = [f"{z}:{s[z]}" for z in ("small", "large") if s[z] not in ("ok", "ok_slow")]
                            row["scale_slow"] = "ok_slow" in (s["small"], s["large"])
                            row["scale"] = ",".join(bad) if bad else "ok"
                        ctl, pz = poison.get(f"{run} {cell} control"), poison.get(f"{run} {cell} poisoned")
                        row["poison"] = ("missing" if not ctl or not pz else "control_fail" if ctl["stage"] != "pass"
                                         else "pass" if pz["stage"] == "pass" else "fail")
                        h = heldout.get((run, cell))
                        row["heldout"] = ("missing" if h is None else "control_fail" if h["control"] != "pass"
                                          else h["heldout"])
                        row["heldout_nan_only"] = bool(h and h["fail_nanguard_only"] == "1")
                        for k in ("scale", "poison", "heldout"):
                            if row[k] == "missing":
                                missing[run, k] += 1
                        row["strict_ok"] = row["scale"] == "ok" and row["poison"] == "pass" and row["heldout"] == "pass"
                        row["strict_first"] = row["strict_ok"] and row["first"]
                lines.append(row)
                c = per_variant[run, label, kset]
                c["cells"] += 1
                c["answered"] += row["state"] == "answered"
                c["first"] += row["first"]
                c["final"] += row["final"]
                c["strict_ok"] += row["strict_ok"]
                c["strict_first"] += row["strict_first"]
                c["cpp_rescue"] += row["cpp_rescue"]

    with open(os.path.join(args.out, "strict_endpoint.jsonl"), "w") as f:
        for r in lines:
            f.write(json.dumps(r) + "\n")

    pct = lambda a, b: f"{100 * a / b:.1f}" if b else "-"
    paper = paper_rates(args.paper_fig) if args.paper_fig else {}
    with open(os.path.join(args.out, "summary.md"), "w") as f:
        f.write("# Strict endpoint per variant\n\nRates are over all requested cells (unanswered cells count as "
                "failures). first = passes the visible tests in round 0, final = passes after repair, strict = also "
                "correct at both benchmark sizes, with poisoned registers and on the held-out tests.\n\n")
        f.write("| run | variant | kernel set | cohort | cells | answered | first % | final % | strict first % | "
                "strict after repair % | cpp rescue cells |\n|---|---|---|---|---|---|---|---|---|---|---|\n")
        cohort = {(r["run"], r["variant"], r["kernel_set"]): r["cohort"] for r in lines}
        for (run, label, kset), c in sorted(per_variant.items()):
            f.write(f"| {run} | {label} | {kset} | {cohort[run, label, kset]} | {c['cells']} | {c['answered']} | "
                    f"{pct(c['first'], c['cells'])} | {pct(c['final'], c['cells'])} | {pct(c['strict_first'], c['cells'])} | "
                    f"{pct(c['strict_ok'], c['cells'])} | {c['cpp_rescue']} |\n")
        f.write("\n## Comparison with the paper's figure of strict pass rates (21 textbook variants)\n\n")
        f.write("| variant | first (rebuilt) | first (paper) | diff | after repair (rebuilt) | after repair (paper) | diff |\n"
                "|---|---|---|---|---|---|---|\n")
        seen = set()
        for (run, label, kset), c in sorted(per_variant.items()):
            if cohort[run, label, kset] != "textbook-21":
                continue
            name = norm(M.TAB_NAMES.get(label, M.display(label)))
            name = {"Claude Opus 5 (no thinking)": "Claude Opus 5 (no thinking)"}.get(name, name)
            a, b = 100 * c["strict_first"] / c["cells"], 100 * c["strict_ok"] / c["cells"]
            p = paper.get(name) or paper.get(name.replace(" (no reasoning)", " (\"no reasoning\")"))
            seen.add(name)
            f.write(f"| {name} | {a:.4f} | {p[0] if p else '-'} | {f'{a - p[0]:+.4f}' if p else '-'} | {b:.4f} | "
                    f"{p[1] if p else '-'} | {f'{b - p[1]:+.4f}' if p else '-'} |\n")
        f.write(f"\nPaper variants without a match in the rebuilt data: {sorted(set(paper) - seen)}\n")
        f.write("\n## Missing checks (final passing answers without a row in the check; counted as not ok)\n\n")
        f.write(", ".join(f"{k}: {v}" for k, v in sorted(missing.items())) or "none")
        f.write("\n")
    print(open(os.path.join(args.out, "summary.md")).read()[:3000])


if __name__ == "__main__":
    main()
