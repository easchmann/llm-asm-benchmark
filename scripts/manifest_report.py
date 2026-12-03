#!/usr/bin/env python3
# tables for paper_inputs.md from the frozen manifest: cohort definitions and totals, the pass-rate table (tab:pass)
# in LaTeX, and the "no answer" / interrupted table for Threats
# usage: python3 scripts/manifest_report.py ~/paper_gaps/freeze/manifest.csv [05-results.tex (keep tab:pass's row order)]
import collections
import csv
import sys

COHORTS = [("textbook-21", "Textbook (24 kernels, L0-L3, 5 repeats)", "desc_full, desc_claude, desc_thinking"),
           ("spark-16", "Spark hydro (9 kernels)", "desc_spark"),
           ("library-16", "Library-grade (fft, cholesky, lu, cg)", "desc_lib"),
           ("open-weight-7", "Open-weight, via C / own plan / teacher plan", "desc_viac, desc_plan, desc_refplan")]


def md(header, rows):
    print("| " + " | ".join(header) + " |")
    print("|" + "---|" * len(header))
    for r in rows:
        print("| " + " | ".join(str(x) for x in r) + " |")
    print()


def i(r, k):
    return int(r[k])


def main():
    rows = list(csv.DictReader(open(sys.argv[1])))
    print("## Cohorts and frozen totals\n")
    out = []
    for key, name, runs in COHORTS:
        sel = [r for r in rows if r["cohort"] == key]
        per_run = collections.Counter(r["run"] for r in sel)
        out.append([name, runs, len({(r["run"], r["variant"]) for r in sel}),
                    ", ".join(f"{k} {v}" for k, v in sorted(per_run.items())),
                    sum(i(r, "cells_expected") for r in sel), sum(i(r, "answered") for r in sel),
                    sum(i(r, "no_answer") for r in sel), sum(i(r, "interrupted") for r in sel),
                    sum(i(r, "pass_first_try") for r in sel), sum(i(r, "pass_after_repair") for r in sel)])
    md(["cohort", "runs", "variants", "variants per run", "cells expected", "answered", "no answer", "interrupted",
        "pass first try", "pass after repair"], out)
    other = [r for r in rows if not r["cohort"]]
    if other:
        print("Not in a paper cohort (control slices and default-reasoning controls of desc_thinking):\n")
        md(["run", "variant", "expected", "answered"], [[r["run"], r["variant"], r["cells_expected"], r["answered"]] for r in other])

    print("## Variants per cohort\n")
    for key, name, _ in COHORTS:
        sel = sorted({(r["display_name"], r["model_id"], r["reasoning"], r["run"]) for r in rows if r["cohort"] == key})
        print(f"**{name}** ({len(sel)}): " + "; ".join(f"{d} (`{m}`, {rs}, {run})" for d, m, rs, run in sel) + "\n")

    tab = [r for r in rows if r["cohort"] == "textbook-21"]
    order = (lambda r: (-i(r, "pass_first_try_pct"), -i(r, "pass_after_repair_pct")))
    how = "sorted by first try, then after repair"
    if len(sys.argv) > 2:  # the draft's row order
        body = open(sys.argv[2]).read().split(r"\label{tab:pass}")[1].split(r"\bottomrule")[0].split(r"\midrule")[1]
        names = [line.split("&")[0].strip() for line in body.strip().splitlines()]
        order = (lambda r: names.index(r["display_name"]) if r["display_name"] in names else len(names))
        how = "rows in the draft's order"
    print(f"## tab:pass (LaTeX body, {how})\n")
    print("```latex")
    for r in sorted(tab, key=order):
        dl = i(r, "delta_L3_L0_first_try_pts")
        print(f"    {r['display_name']} & {r['pass_first_try_pct']} & {r['pass_after_repair_pct']} & ${dl:+d}$ \\\\".replace("$+0$", "$0$"))
    print("```\n")
    print("Denominators (answered cells) of tab:pass: " + ", ".join(
        f"{r['display_name']} {r['answered']}" for r in tab if r["answered"] != r["cells_expected"]) + " (all others 480).\n")

    print("## No answer and interrupted cells (Threats)\n")
    md(["run", "kernel set", "variant", "expected", "answered", "no answer", "no answer by kernel",
        "interrupted (count as not passing after repair)"],
       [[r["run"], r["kernel_set"], r["display_name"], r["cells_expected"], r["answered"], r["no_answer"],
         r["no_answer_by_kernel"].replace(";", ", ") or "-", r["interrupted"]]
        for r in rows if i(r, "no_answer") or i(r, "interrupted")])

    print("## Threats, paragraph \"Missing answers\" (LaTeX, generated)\n")
    na = [r for r in rows if r["cohort"] and i(r, "no_answer")]
    def kern(r):
        ks = [kv.split(":") for kv in r["no_answer_by_kernel"].split(";") if kv]
        return ", ".join(f"{n} \\texttt{{{k.replace('_', '\\_')}}}" for k, n in sorted(ks, key=lambda x: -int(x[1])))
    where = {"textbook": "textbook kernels", "spark": "Spark kernels", "library": "library-grade kernels"}
    parts = [f"{r['display_name']} on the {where[r['kernel_set']]} ({r['no_answer']} of {r['cells_expected']}: {kern(r)})" for r in na]
    total = sum(i(r, "cells_expected") for r in rows if r["cohort"])
    print("```latex")
    print("Cells for which the gateway returned no answer are excluded from the pass rates; every other variant answered every cell. "
          "The exceptions are " + "; ".join(parts) + f". In total {sum(i(r, 'no_answer') for r in na)} of {total} cells of the "
          "paper's cohorts have no answer. Cells whose repair was cut off by a gateway error or the output-token cap count as not passing after repair ("
          + ", ".join(f"{r['display_name']} {r['interrupted']} ({r['run'].replace('_', '\\_')})" for r in rows if r["cohort"] and i(r, "interrupted")) + ").")
    print("```")


if __name__ == "__main__":
    main()
