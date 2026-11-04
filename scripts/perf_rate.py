#!/usr/bin/env python3
# throughput mode: time one program at the large size on --core while N-1 copies of the same program run its timed
# loop on other cores of the same socket (one per L3 first, then the second core of each L3), memory on that node
# the measured copy is the unchanged bench binary of perf_run.py; the load copies are kernels/desc/common/load.c
# programs: per kernel the reference, gcc -O3, hand.S, the fastest LLM program and per model (run) the median one
# results: OUT/rate.jsonl, OUT/rate.log; resumable
# usage: python3 scripts/perf_rate.py [--copies 1,8,16] [--core 20] [--out results/perf] [--estimate]

import argparse
import collections
import json
import os
import random
import signal
import statistics
import subprocess
import time

from gen_desc import DESC, ROOT
from perf_run import (MAX_TRIES, REFERENCE, Builder, Machine, cpu_list, cpu_times, busy, environment, harness_id,
                      kernels, limits, load_timings, valid_rows, warm_up)

SIZE = "large"
VARIANTS = [REFERENCE, "gcc-O3-native", "hand"]
FOREIGN_BUSY, READY_TIMEOUT, SETTLE, CANARY_EVERY = 0.10, 120, 1.0, 50


def socket_cores(core, node):
    cpus = cpu_list(f"/sys/devices/system/node/node{node}/cpulist")
    first = lambda c: min(cpu_list(f"/sys/devices/system/cpu/cpu{c}/topology/thread_siblings_list"))
    physical = sorted({first(c) for c in cpus})
    l3 = collections.defaultdict(list)
    for c in physical:
        l3[min(cpu_list(f"/sys/devices/system/cpu/cpu{c}/cache/index3/shared_cpu_list"))].append(c)
    groups = sorted(l3.values(), key=lambda g: core not in g)
    for g in groups:
        g.sort(key=lambda c: c != core)
    order = [g[i] for i in range(max(map(len, groups))) for g in groups if i < len(g)]
    return cpus, order


class Loader(Builder):
    def load_exe(self, kernel, h):
        path = os.path.join(self.bin_dir, kernel, harness_id(kernel), h + ".load")
        if os.path.exists(path):
            return path, ""
        ref = os.path.join(self.tmp, kernel + "_ref.o")
        if not os.path.exists(ref):
            subprocess.run(["gcc", "-O2", "-I", os.path.join(DESC, "common"), "-c", os.path.join(DESC, kernel, "ref.c"), "-o", ref], check=True)
        r = subprocess.run(["gcc", "-O2", "-I", os.path.join(DESC, "common"),
                            f"-DBENCH_C=\"{os.path.join(DESC, kernel, 'bench.c')}\"",
                            os.path.join(DESC, "common", "load.c"), ref, os.path.join(self.obj_dir, h + ".o"),
                            "-o", path, "-lm"], capture_output=True, text=True)
        return (path, "") if r.returncode == 0 else (None, r.stderr[-2000:])


def run_copies(builder, machine, cpus, order, kernel, h, copies):
    exe, err = builder.exe(kernel, h)
    load, err2 = builder.load_exe(kernel, h)
    if not exe or not load:
        return {"status": "link_fail", "detail": [err or err2], "contended": False}
    used = order[:copies]
    watch = [c for c in cpus if c not in used]
    procs = []
    try:
        for c in used[1:]:
            procs.append(subprocess.Popen(["taskset", "-c", str(c), "numactl", "--membind", str(machine.node), load,
                                           SIZE], stdout=subprocess.PIPE, text=True, preexec_fn=limits,
                                          start_new_session=True))
        deadline = time.time() + READY_TIMEOUT
        for p in procs:
            if p.stdout.readline().strip() != "ready" or time.time() > deadline:
                return {"status": "load_fail", "contended": False}
        time.sleep(SETTLE if procs else 0)
        before = cpu_times()
        row = machine.run(exe, SIZE)
        after = cpu_times()
        if any(p.poll() is not None for p in procs):
            row = {"status": "load_died"}
    finally:
        for p in procs:
            if p.poll() is None:
                os.killpg(p.pid, signal.SIGKILL)
            p.wait()
    for k in ("busy_sibling", "busy_l3", "busy_node", "contended"):
        row.pop(k, None)
    row["cores"] = used
    row["busy_foreign"] = round(max(busy(before, after, watch), default=0), 3)
    row["contended"] = row["busy_foreign"] > FOREIGN_BUSY
    return row


def select(out, host, core):
    programs = [json.loads(l) for l in open(os.path.join(out, "programs.jsonl"))]
    rows = [r for r in valid_rows(load_timings(out)) if (r["host"], r["core"]) == (host, core)
            and r["size"] == SIZE and r["status"] == "ok" and not r["contended"]]
    med = collections.defaultdict(list)
    for r in rows:
        med[r["hash"], r["kernel"]].append(r["med_ns"])
    med = {k: statistics.median(v) for k, v in med.items()}
    picks = collections.defaultdict(set)
    groups = collections.defaultdict(list)
    for p in programs:
        key = (p["hash"], p["kernel"])
        if key not in med:
            continue
        if p["run"] == "baseline":
            if p["variant"] in VARIANTS:
                picks[key].add(p["variant"])
        else:
            groups[p["kernel"], f"{p['model'].split('/')[-1]} ({p['run']})"].append(key)
    for (kernel, group), keys in groups.items():
        keys = sorted(set(keys), key=lambda k: med[k])
        picks[keys[(len(keys) - 1) // 2]].add("median " + group)
    for kernel in kernels():
        llm = [k for (kk, _), ks in groups.items() if kk == kernel for k in ks]
        if llm:
            picks[min(llm, key=lambda k: med[k])].add("fastest LLM")
    return {k: sorted(v) for k, v in picks.items()}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--copies", default="1,8,16")
    p.add_argument("--core", type=int, default=20)
    p.add_argument("--out", default=os.path.join(ROOT, "results", "perf"))
    p.add_argument("--seed", type=int, default=1)
    p.add_argument("--estimate", action="store_true")
    args = p.parse_args()
    machine = Machine(args.core)
    cpus, order = socket_cores(args.core, machine.node)
    counts = [int(c) for c in args.copies.split(",")]
    assert all(1 <= c <= len(order) for c in counts), f"at most {len(order)} copies on node {machine.node}"
    os.sched_setaffinity(0, [c for c in os.sched_getaffinity(0) if c not in cpus] or os.sched_getaffinity(0))
    builder = Loader(args.out)
    env = environment(args.core, machine.node)
    path = os.path.join(args.out, "rate.jsonl")

    def log(msg):
        line = time.strftime("%Y-%m-%d %H:%M:%S ") + msg
        print(line, flush=True)
        with open(os.path.join(args.out, "rate.log"), "a") as f:
            f.write(line + "\n")

    picks = select(args.out, env["host"], args.core)
    old = [json.loads(l) for l in open(path)] if os.path.exists(path) else []
    old = [r for r in old if r.get("type") == "timing" and r["harness"] == harness_id(r["kernel"])
           and (r["host"], r["core"]) == (env["host"], args.core)]
    done = {(r["hash"], r["kernel"], r["copies"]) for r in old if r["role"] == "job"
            and (not r["contended"] or r["try"] >= MAX_TRIES)}
    jobs = [(h, k, c) for h, k in sorted(picks) for c in counts if (h, k, c) not in done]
    log(f"{len(picks)} programs x copies {counts} on cores {order[:max(counts)]}: {len(jobs)} measurements to do")
    if args.estimate:
        return
    for h, k in picks:
        if not builder.load_exe(k, h)[0]:
            log(f"load build failed: {k} {h}")

    session = time.strftime("%Y%m%dT%H%M%S")
    with open(path, "a") as f:
        f.write(json.dumps({"type": "env", "session": session, "order": order, **env}) + "\n")

    def measure(h, kernel, copies, role, attempt=1):
        row = run_copies(builder, machine, cpus, order, kernel, h, copies)
        row = {"type": "timing", "session": session, "time": time.time(), "host": env["host"], "core": args.core,
               "harness": harness_id(kernel), "hash": h, "kernel": kernel, "size": SIZE, "copies": copies,
               "role": role, "try": attempt, "labels": picks.get((h, kernel), []), **row}
        with open(path, "a") as f:
            f.write(json.dumps(row) + "\n")
        return row

    def measure_final(h, kernel, copies, role):
        for attempt in range(1, MAX_TRIES + 1):
            row = measure(h, kernel, copies, role, attempt)
            if not row["contended"]:
                break
            time.sleep(10)
        return row

    warm_up(builder, machine, log)
    reference = {k: h for (h, k), labels in picks.items() if REFERENCE in labels}
    for k in sorted(reference):
        measure_final(reference[k], k, 1, "baseline")
    rng = random.Random(args.seed)
    rng.shuffle(jobs)
    start = time.time()
    for n, (h, kernel, copies) in enumerate(jobs, 1):
        row = measure_final(h, kernel, copies, "job")
        eta = (time.time() - start) / n * (len(jobs) - n)
        log(f"[{n}/{len(jobs)}] {kernel} x{copies} {h[:8]} {row['status']}"
            + (f" {row['med_ns'] / 1e6:.3f} ms" if row.get("med_ns") else "")
            + (" contended" if row["contended"] else "") + f"  eta {eta / 3600:.1f} h")
        if n % CANARY_EVERY == 0:
            k = sorted(reference)[n // CANARY_EVERY % len(reference)]
            measure_final(reference[k], k, 1, "canary")
    for k in sorted(reference):
        measure_final(reference[k], k, 1, "baseline_end")
    log("done")


if __name__ == "__main__":
    main()
