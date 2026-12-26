#!/usr/bin/env python3
"""Detection of the faulty variants (harness/kernels/*/mutants/*.S) by the visible tests and by the held-out tests.

Input: mutants.jsonl of `heldout_recheck.py --mutants` (one row per program with the control run and the held-out runs).
Rules
- visible tests detect a variant if the build against the unchanged driver ("control") does not pass.
- held-out tests detect a variant if the control passes and at least one of the four main held-out configurations
  (seeds 1-3, misaligned) does not pass; the NaN guard-zone run is reported separately.
- "either": detected by the visible tests or the held-out tests.
- kernels named rn_* (renamed copies used for the contamination check) are listed separately and not part of the
  variants of the textbook and library kernels. hand.S of every kernel is the known-good program; it must
  pass everything.
usage: python3 scripts/check/mutant_table.py --in mutants.jsonl --out DIR"""
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse, collections, csv, json, os
from heldout_recheck import MAIN, kernel_set


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="inp", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    rows = [json.loads(l) for l in open(args.inp)]
    table, good = [], []
    for r in rows:
        kernel, name = r["key"].split(" ", 1)
        stage = lambda cfg: r.get(cfg, {}).get("stage", "missing")
        control_pass = stage("control") == "pass"
        held = control_pass and any(stage(c) != "pass" for c in MAIN)
        nan = control_pass and stage("nanguard") != "pass"
        entry = {"kernel": kernel, "set": "renamed" if kernel.startswith("rn_") else kernel_set(kernel), "variant": name,
                 "visible": not control_pass, "heldout": bool(held), "nanguard": bool(nan),
                 "control": stage("control"), **{c: stage(c) for c in MAIN}, "nanguard_stage": stage("nanguard")}
        entry["either"] = entry["visible"] or entry["heldout"]
        (good if name == "hand" else table).append(entry)
    with open(os.path.join(args.out, "mutant_detection.csv"), "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(table[0]))
        w.writeheader()
        w.writerows(table)
    with open(os.path.join(args.out, "mutant_summary.md"), "w") as f:
        f.write("# Faulty variants: detection by the visible and the held-out tests\n\n")
        f.write("| kernel set | variants | detected by visible tests | missed by visible tests | missed ones caught by held-out "
                "tests | detected by visible or held-out | missed by both | missed by both, caught by NaN guard |\n"
                "|---|---|---|---|---|---|---|---|\n")
        total = collections.Counter()
        n_all = sum(t["set"] != "renamed" for t in table)
        for kset in ("textbook", "library", f"all ({n_all})", "renamed"):
            xs = [t for t in table if t["set"] == kset or (kset == f"all ({n_all})" and t["set"] != "renamed")]
            c = {"n": len(xs), "vis": sum(t["visible"] for t in xs), "miss": sum(not t["visible"] for t in xs),
                 "held": sum((not t["visible"]) and t["heldout"] for t in xs), "either": sum(t["either"] for t in xs),
                 "both": sum(not t["either"] for t in xs), "nan": sum((not t["either"]) and t["nanguard"] for t in xs)}
            f.write(f"| {kset} | {c['n']} | {c['vis']} | {c['miss']} | {c['held']} | {c['either']} | {c['both']} | {c['nan']} |\n")
        f.write(f"\nKnown-good programs (hand.S): {len(good)}, passing the visible and the four main held-out runs: "
                f"{sum(g['control'] == 'pass' and not g['heldout'] for g in good)}; failing the NaN guard run: "
                f"{sum(g['nanguard'] for g in good)}.\n")
        f.write("\n## Variants the visible tests miss\n\n| kernel | variant | caught by held-out | which main run fails | NaN guard |\n|---|---|---|---|---|\n")
        for t in table:
            if not t["visible"] and t["set"] != "renamed":
                f.write(f"| {t['kernel']} | {t['variant']} | {'yes' if t['heldout'] else 'no'} | "
                        f"{','.join(c for c in MAIN if t[c] != 'pass') or '-'} | {'caught' if t['nanguard'] else '-'} |\n")
    print(open(os.path.join(args.out, "mutant_summary.md")).read())


if __name__ == "__main__":
    main()
