#!/usr/bin/env python3
# offline recheck of passing answers for dependence on undefined register contents: the drivers of every final passing
# answer are rebuilt against a copy of harness/common whose ABI trampoline (check.h) also fills, just before the
# call, ymm8-15 completely, bits 64-255 of ymm0-7 (the low 64 bits may hold double arguments) and rax, r10, r11 with
# a quiet-NaN pattern. Vector registers and those three are caller-saved and carry no arguments here, so a correct
# answer cannot depend on them; the official harness leaves them as the test program had them (often zero).
# Each answer is also rebuilt against the unchanged headers (control). The official harness and results are not touched.
# usage: python3 scripts/check/poison_recheck.py RUN_DIR... --out DIR [--jobs 12] > recheck.md
#        a RUN_DIR may be RECORDS_DIR=CODE_DIR (records from a frozen copy without code/, code from CODE_DIR/code)
# results are cached in DIR/recheck.jsonl; rows already there are not rechecked (copy earlier rows in to skip them)
# the final attempt of a cell is the one that finished last by its time field (desc_repair.trajectories)

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import collections
import concurrent.futures
import json
import os
import shutil
import subprocess

from desc_analysis import short
from desc_repair import trajectories
from gen_desc import C_FLAGS, COMMON, KERNELS, load_records, run
from md import heading, table
from perf_run import answer_file

JUNK = "0x7ffc5b5b5b5b5b5b"
POISON = (["    vbroadcastsd abi_junk(%rip), %ymm15\n"]
          + [f"    vmovapd %ymm15, %ymm{k}\n" for k in range(8, 15)]
          + [line for k in range(8) for line in (f"    vmovhpd abi_junk(%rip), %xmm{k}, %xmm{k}\n",
                                                 f"    vinsertf128 $1, %xmm15, %ymm{k}, %ymm{k}\n")]
          + [f"    movabsq ${JUNK}, %{r}\n" for r in ("rax", "r10", "r11")])
CALL = '    "    call *abi_target(%rip)\\n"\n'


def headers(out):
    """common/ unchanged (control) and with the poisoning trampoline"""
    dirs = {}
    for name in ("control", "poisoned"):
        d = os.path.join(out, "common_" + name)
        shutil.rmtree(d, ignore_errors=True)
        shutil.copytree(COMMON, d)
        dirs[name] = d
    path = os.path.join(dirs["poisoned"], "check.h")
    src = open(path).read()
    assert src.count(CALL) == 1
    lines = "".join(f'    "{l[:-1]}\\n"\n' for l in POISON)
    src = src.replace(CALL, lines + CALL)
    src = src.replace('__asm__(\n    ".text\\n"', f'__asm__(\n    ".section .rodata\\n"\n    "abi_junk: .quad {JUNK}\\n"\n'
                      '    ".text\\n"', 1)
    assert "abi_junk: .quad" in src
    open(path, "w").write(src)
    return dirs


def check(answer, kernel, inc, exe):
    os.makedirs(os.path.dirname(exe), exist_ok=True)
    c = answer.endswith(".c")
    r = subprocess.run(["gcc", *(C_FLAGS if c else []), "-c", answer, "-o", exe + ".o"], capture_output=True, text=True)
    if r.returncode:
        return {"stage": "build_fail"}
    kdir = os.path.join(KERNELS, kernel)
    r = subprocess.run(["gcc", "-O2", "-I", inc, os.path.join(kdir, "driver.c"), os.path.join(kdir, "ref.c"),
                        exe + ".o", "-o", exe, "-lm"], capture_output=True, text=True)
    if r.returncode:
        return {"stage": "link_fail"}
    stage, sizes, text, _ = run(exe)
    fails = [l for l in text.splitlines() if ": fail " in l or "crashed" in l or "did not finish" in l]
    return {"stage": stage, "first_failure": fails[0][:200] if fails else None}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("run_dirs", nargs="+")
    p.add_argument("--out", required=True)
    p.add_argument("--jobs", type=int, default=12)
    args = p.parse_args()
    os.makedirs(args.out, exist_ok=True)
    inc = headers(args.out)
    answers = []
    for arg in args.run_dirs:
        d, codes = arg.split("=", 1) if "=" in arg else (arg, arg)
        run_name = os.path.basename(os.path.normpath(d))
        for rounds in trajectories(load_records(d)).values():
            r = rounds[-1]
            if r["stage"] == "pass":
                answers.append((run_name, r["model"], r["kernel"], r["cell"], answer_file(codes, r)))
    cache_path = os.path.join(args.out, "recheck.jsonl")
    cache = {}
    if os.path.exists(cache_path):
        for l in open(cache_path):
            row = json.loads(l)
            cache[row["key"]] = row
    jobs = [(f"{run_name} {cell} {mode}", kernel, path, mode) for run_name, _, kernel, cell, path in answers
            if path for mode in ("control", "poisoned")]
    todo = [j for j in jobs if j[0] not in cache]

    def task(key, kernel, path, mode):
        exe = os.path.join(args.out, "bin", mode, key.split()[0], key.split()[1])
        return {"key": key, **check(path, kernel, inc[mode], exe)}

    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool, open(cache_path, "a") as f:
        for row in pool.map(lambda j: task(*j), todo):
            cache[row["key"]] = row
            f.write(json.dumps(row) + "\n")

    heading("Passing answers rechecked with poisoned caller-saved registers")
    print("control: the drivers rebuilt with the unchanged headers; poisoned: ymm8-15, bits 64-255 of ymm0-7, rax, r10 "
          "and r11 filled with a NaN pattern before the call.\n")
    groups = collections.defaultdict(list)
    for a in answers:
        groups[a[0], a[1]].append(a)
    rows, lost = [], []
    for (run_name, model), xs in sorted(groups.items()):
        ctl = sum(cache.get(f"{run_name} {a[3]} control", {}).get("stage") == "pass" for a in xs)
        poi = [a for a in xs if cache.get(f"{run_name} {a[3]} control", {}).get("stage") == "pass"
               and cache.get(f"{run_name} {a[3]} poisoned", {}).get("stage") != "pass"]
        lost += [(a, cache.get(f"{run_name} {a[3]} poisoned", {})) for a in poi]
        rows.append([f"{short(model)} ({run_name})", len(xs), ctl, len(poi), f"{100 * len(poi) / len(xs):.1f}%"])
    table(["model (run)", "passing answers", "pass again (control)", "fail when poisoned", "share"], rows)
    heading("Answers that fail when poisoned")
    table(["run", "cell", "stage", "first failure"],
          [[a[0], a[3], r.get("stage"), (r.get("first_failure") or "").replace("|", "/")] for a, r in sorted(lost)])


if __name__ == "__main__":
    main()
