#!/usr/bin/env python3
# Compares the counter table written by counters_analyze.py --tex with the table of the paper (tab:counters-o3):
# every cell as relative difference, summary per column, and the cells that differ by more than the threshold.
# usage: python3 scripts/counters_compare.py NEW_TABLES_TEX PAPER_APPENDIX_TEX [--threshold 0.1] > comparison.md
import argparse
import re
import statistics

COLS = ["speed", "instr.", "IPC", "br. miss", "L1D miss", "L2 miss", "L3 miss", "DRAM B"]


def parse(path, label=None):
    text = open(path).read()
    if label:
        text = text[text.index(f"\\label{{{label}}}"):]
    text = text[text.index("\\midrule"):text.index("\\bottomrule")]
    rows, kernel = {}, None
    for line in text.splitlines():
        m = re.match(r"\s*(\\texttt\{(\w+)\})?\s*&\s*(.*?)\s*&\s*(.*?)\s*\\\\", line)
        if not m or "addlinespace" in line:
            continue
        kernel = m.group(2) or kernel
        cells = [c.strip() for c in line.rstrip("\\ ").split("&")]
        vals = cells[2:]
        try:
            rows[kernel, cells[1]] = [float(v) for v in vals]
        except ValueError:
            continue
    return rows


def main():
    p = argparse.ArgumentParser()
    p.add_argument("new")
    p.add_argument("paper")
    p.add_argument("--threshold", type=float, default=0.10)
    a = p.parse_args()
    new, old = parse(a.new), parse(a.paper, "tab:counters-o3")
    keys = [k for k in old if k in new]
    print(f"# Counter table against the paper\n\n{len(old)} rows in the paper, {len(new)} in this run, {len(keys)} in both; "
          f"missing here: {sorted(set(old) - set(new))}; only here: {sorted(set(new) - set(old))}\n")
    print("| column | cells | median |rel. diff| | 90th percentile | max | beyond %.0f%% |\n|---|---|---|---|---|---|" % (100 * a.threshold))
    diffs = {c: [] for c in COLS}
    cells = []
    for k in keys:
        for c, n, o in zip(COLS, new[k], old[k]):
            d = abs(n / o - 1) if o else (0 if n == 0 else float("inf"))
            diffs[c].append(d)
            cells.append((d, k, c, n, o))
    for c in COLS:
        v = sorted(diffs[c])
        print(f"| {c} | {len(v)} | {100 * statistics.median(v):.1f}% | {100 * v[int(0.9 * (len(v) - 1))]:.1f}% | "
              f"{100 * v[-1]:.1f}% | {sum(x > a.threshold for x in v)} |")
    print("\n| kernel | program | column | this run | paper | rel. diff |\n|---|---|---|---|---|---|")
    for d, k, c, n, o in sorted(cells, reverse=True):
        if d > a.threshold:
            print(f"| {k[0]} | {k[1]} | {c} | {n:g} | {o:g} | {100 * d:.0f}% |")


if __name__ == "__main__":
    main()
