#!/usr/bin/env python3
# offline sensitivity check of the .S convention: answers are built through the C preprocessor, so a '#' comment such as
# "# if n == 0" or "# else" is read as a directive and the build fails. For every cell whose final round failed with
# such a preprocessor error, the rounds that failed with it are rebuilt with those comment lines turned into '//' comments
# (directives the answer uses on purpose are kept) and run through the usual check, in order; the cell counts as rescued
# at the first round that then passes. The official harness and results are not touched.
# usage: python3 scripts/check/cpp_recheck.py RUN_DIR... --out DIR [--jobs 12] > cpp_recheck.md
#        a RUN_DIR may be RECORDS_DIR=CODE_DIR (records from a frozen copy without code/, code from CODE_DIR/code)
# results are cached in DIR/cpp_recheck.jsonl; the final attempt of a cell is the one that finished last by its time field

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import collections
import concurrent.futures
import json
import os
import re

from desc_analysis import short
from desc_repair import trajectories
from gen_desc import KERNELS, check, load_records
from md import heading, table
from perf_run import answer_file

CPP_ERROR = re.compile(r"unterminated #|#else without|#endif without|#else after|#elif|missing binary operator|"
                       r"in preprocessor expression|#error|#include expects|#import expects|is not a valid filename")
DIRECTIVE = re.compile(r"^\s*#\s*(define|undef|include|ifdef|ifndef|if|elif|else|endif)\b")
ON_PURPOSE = re.compile(r"(?m)^\s*#\s*(define|undef|include|ifdef|ifndef)\b")


def cpp_failed(r):
    return bool(CPP_ERROR.search(" ".join(map(str, r.get("error_lines") or [])) + str(r.get("first_error") or "")))


def neutralise(src):
    """'#' comment lines -> '//' comments; if the answer uses directives on purpose, directive lines are kept"""
    keep = bool(ON_PURPOSE.search(src))
    return "".join(re.sub(r"^(\s*)#", r"\1//", l) if l.lstrip().startswith("#") and not (keep and DIRECTIVE.match(l))
                   else l for l in src.splitlines(keepends=True)), keep


def recheck(path, kernel, out_dir, key):
    src, keep = neutralise(open(path).read())
    d = os.path.join(out_dir, "bin", *key.split()[:1])
    os.makedirs(d, exist_ok=True)
    asm = os.path.join(d, key.split()[1] + ".S")
    open(asm, "w").write(src)
    stage, _, text, _ = check(asm, os.path.join(KERNELS, kernel), asm[:-2])
    return {"key": key, "stage": stage, "kept_directives": keep, "still_cpp": bool(CPP_ERROR.search(text or ""))}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("run_dirs", nargs="+")
    p.add_argument("--out", required=True)
    p.add_argument("--jobs", type=int, default=12)
    args = p.parse_args()
    os.makedirs(args.out, exist_ok=True)
    cells, totals = [], collections.Counter()
    for arg in args.run_dirs:
        d, codes = arg.split("=", 1) if "=" in arg else (arg, arg)
        run_name = os.path.basename(os.path.normpath(d))
        for rounds in trajectories(load_records(d)).values():
            last = rounds[-1]
            if last["stage"] == "no_answer":
                continue
            totals[run_name, last["model"]] += 1
            if last["stage"] != "pass" and cpp_failed(last):
                hits = [(r, answer_file(codes, r)) for r in rounds if cpp_failed(r)]
                cells.append((run_name, last["model"], last["kernel"], last["cell"], [(r["round"], f) for r, f in hits if f]))
    cache_path = os.path.join(args.out, "cpp_recheck.jsonl")
    cache = {}
    if os.path.exists(cache_path):
        for l in open(cache_path):
            row = json.loads(l)
            cache[row["key"]] = row
    jobs = [(f, kernel, f"{run_name} {cell}.r{rnd}") for run_name, _, kernel, cell, hits in cells for rnd, f in hits]
    todo = [j for j in jobs if j[2] not in cache]
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool, open(cache_path, "a") as f:
        for row in pool.map(lambda j: recheck(j[0], j[1], args.out, j[2]), todo):
            cache[row["key"]] = row
            f.write(json.dumps(row) + "\n")

    heading("Cells lost to '#' comments read as preprocessor directives")
    print("Cells whose final round failed with a preprocessor error. Their rounds with that error were rebuilt with the "
          "'#' comment lines turned into '//' comments (directives used on purpose kept) and checked as usual; rescued = "
          "a round that then passes (the earliest is counted). Upper bound: without the error the repair loop would "
          "have taken a different path.\n")
    groups = collections.defaultdict(list)
    for c in cells:
        groups[c[0], c[1]].append(c)
    rows, after = [], collections.Counter()
    for (run_name, model), cs in sorted(groups.items()):
        rescued = 0
        for run_name_, _, _, cell, hits in cs:
            res = [cache.get(f"{run_name_} {cell}.r{rnd}", {}) for rnd, _ in hits]
            if any(r.get("stage") == "pass" for r in res):
                rescued += 1
            else:
                after[next((r.get("stage") for r in reversed(res) if r), "missing")] += 1
        n = totals[run_name, model]
        rows.append([f"{short(model)} ({run_name})", n, len(cs), f"{100 * len(cs) / n:.1f}%", rescued,
                     f"{100 * rescued / n:.1f}%"])
    table(["model (run)", "answered cells", "final failure with a preprocessor error", "share",
           "rescued", "pass-rate gain (points)"], rows)
    heading("Stage of the last such round of the cells not rescued")
    table(["stage after the fix", "cells"], [[s, n] for s, n in after.most_common()])


if __name__ == "__main__":
    main()
