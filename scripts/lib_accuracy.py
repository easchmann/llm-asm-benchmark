#!/usr/bin/env python3
# accuracy of the passing answers against the library baselines (LIBRARIES in perf_run.py) at the benchmark sizes:
# each answer object built by perf_run.py is linked with a bench.c whose reference is the library (bench.c compiled with
# -Dref_<kernel>=lib_<kernel>, the shim with -D<name>=lib_<kernel>) and run with "check", so rel_err is the norm-wise
# difference answer vs library (max |a - b| / max |b| per output array, the worst array). Next to it: answer vs ref.c
# (the usual harness) and library vs ref.c. Functional only, no timing: runs anywhere, pinned to cores 0-15.
# usage: python3 scripts/lib_accuracy.py RUN_DIR... --perf DIR [--out DIR2] [--jobs 8] > accuracy.md
# --perf is only read (programs.jsonl, code/obj); builds and the cache accuracy.jsonl (one row per program, size and
# comparison) go to --out (default: --perf)

import argparse
import collections
import concurrent.futures
import json
import os
import statistics
import subprocess

from desc_analysis import short
from gen_desc import DESC
from md import heading, table
from perf_run import LIBRARIES, SIZES, function_name, harness_id

PIN = ["taskset", "-c", "0-15"]


def build(work, kernel, variant):
    """the two harnesses of a kernel: (bench with ref.c, bench with the library as reference, link flags)"""
    shim, cflags, lflags, _ = LIBRARIES[variant]
    d = os.path.join(work, kernel, harness_id(kernel), variant)
    os.makedirs(d, exist_ok=True)
    inc = ["-I", os.path.join(DESC, "common")]
    objs = {"bench": os.path.join(d, "bench.o"), "ref": os.path.join(d, "ref.o"),
            "bench_lib": os.path.join(d, "bench_lib.o"), "shim": os.path.join(d, "shim.o"),
            "shim_lib": os.path.join(d, "shim_lib.o")}
    src = os.path.join(DESC, kernel)
    name = function_name(kernel)
    for cmd in (["gcc", "-O2", *inc, "-c", os.path.join(src, "bench.c"), "-o", objs["bench"]],
                ["gcc", "-O2", "-c", os.path.join(src, "ref.c"), "-o", objs["ref"]],
                ["gcc", "-O2", *inc, f"-Dref_{name}=lib_{kernel}", f"-Dref_{kernel}=lib_{kernel}", "-c",
                 os.path.join(src, "bench.c"), "-o", objs["bench_lib"]],
                ["gcc", "-O2", *cflags, f"-DK_{kernel}", "-c", os.path.join(DESC, "common", shim), "-o", objs["shim"]],
                ["gcc", "-O2", *cflags, f"-DK_{kernel}", f"-D{name}=lib_{kernel}", "-c",
                 os.path.join(DESC, "common", shim), "-o", objs["shim_lib"]]):
        subprocess.run(cmd, check=True, capture_output=True)
    return objs, lflags


def run(work, objs, lflags, label, parts, size):
    exe = os.path.join(work, "bin", label)
    os.makedirs(os.path.dirname(exe), exist_ok=True)
    if not os.path.exists(exe):   # small and large of a program run at the same time: link, then rename
        tmp = f"{exe}.{size}.tmp"
        r = subprocess.run(["gcc", *parts, "-o", tmp, *lflags, "-lm"], capture_output=True, text=True)
        if r.returncode:
            return {"status": "link_fail"}
        os.replace(tmp, exe)
    try:
        p = subprocess.run([*PIN, exe, size, "check"], capture_output=True, text=True, timeout=600)
    except subprocess.TimeoutExpired:
        return {"status": "timeout"}
    lines = p.stdout.strip().splitlines()
    return json.loads(lines[-1]) if p.returncode == 0 and lines and lines[-1].startswith("{") else \
        {"status": "crash" if p.returncode < 0 else "error"}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("run_dirs", nargs="+")
    p.add_argument("--perf", required=True)
    p.add_argument("--out")
    p.add_argument("--jobs", type=int, default=8)
    args = p.parse_args()
    runs = {os.path.basename(os.path.normpath(d)) for d in args.run_dirs}
    programs = [json.loads(l) for l in open(os.path.join(args.perf, "programs.jsonl"))]
    variant_of = {k: v for v, (*_, ks) in LIBRARIES.items() for k in ks}
    answers = [r for r in programs if r["run"] in runs and r["hash"] and r["kernel"] in variant_of]
    out = args.out or args.perf
    work = os.path.join(out, "accuracy")
    cache_path = os.path.join(out, "accuracy.jsonl")
    cache = {}
    if os.path.exists(cache_path):
        for l in open(cache_path):
            r = json.loads(l)
            cache[r["key"]] = r
    harness = {k: build(work, k, variant_of[k]) for k in sorted({r["kernel"] for r in answers})}

    def task(key, kernel, label, parts, size):
        objs, lflags = harness[kernel]
        return {"key": key, **run(work, objs, lflags, label, parts, size)}

    jobs = []
    for kernel, (objs, _) in harness.items():
        hid = harness_id(kernel)
        for size in SIZES:
            jobs.append((f"{kernel} {hid} library {size}", kernel, f"{kernel}/{hid}/library", [objs["bench"], objs["ref"], objs["shim"]], size))
    for r in {(r["kernel"], r["hash"]) for r in answers}:
        kernel, h = r
        hid = harness_id(kernel)
        obj = os.path.join(args.perf, "code", "obj", h + ".o")
        objs = harness[kernel][0]
        for size in SIZES:
            jobs.append((f"{kernel} {hid} {h} ref {size}", kernel, f"{kernel}/{hid}/{h}.ref", [objs["bench"], objs["ref"], obj], size))
            jobs.append((f"{kernel} {hid} {h} lib {size}", kernel, f"{kernel}/{hid}/{h}.lib", [objs["bench_lib"], objs["shim_lib"], obj], size))
    todo = [j for j in jobs if j[0] not in cache or cache[j[0]]["status"] == "error"]
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool, open(cache_path, "a") as f:
        for row in pool.map(lambda j: task(*j), todo):
            cache[row["key"]] = row
            f.write(json.dumps(row) + "\n")

    def err(key):
        r = cache.get(key, {})
        return r.get("rel_err") if r.get("status") in ("ok", "wrong_large") else None

    heading("Libraries vs ref.c at the benchmark sizes (norm-wise difference)")
    table(["kernel", "library"] + SIZES,
          [[k, variant_of[k]] + [f"{err(f'{k} {harness_id(k)} library {s}'):.1e}" if err(f"{k} {harness_id(k)} library {s}")
                                 is not None else "-" for s in SIZES] for k in sorted(harness)])

    heading("Passing answers: norm-wise difference to the library and to ref.c (median [max] over the timed answers)")
    print("Answers that crash or time out at a size are left out of that size.\n")
    groups = collections.defaultdict(list)
    for r in answers:
        groups[f"{short(r['model'])} ({r['run']})"].append(r)
    rows = []
    for g in sorted(groups):
        for size in SIZES:
            lib, ref = [], []
            for r in {(r["kernel"], r["hash"]) for r in groups[g]}:
                hid = harness_id(r[0])
                a, b = err(f"{r[0]} {hid} {r[1]} lib {size}"), err(f"{r[0]} {hid} {r[1]} ref {size}")
                if a is not None and b is not None:
                    lib.append(a)
                    ref.append(b)
            fmt = lambda xs: f"{statistics.median(xs):.1e} [{max(xs):.1e}]" if xs else "-"
            above = sum(x > 1e-8 for x in lib)
            rows.append([g, size, len(lib), fmt(lib), fmt(ref), above])
    table(["model (run)", "size", "answers", "vs library", "vs ref.c", "differ from the library by > 1e-8"], rows)


if __name__ == "__main__":
    main()
