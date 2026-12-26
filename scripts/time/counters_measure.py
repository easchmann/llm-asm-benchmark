#!/usr/bin/env python3
# Hardware-counter session for the programs of counters_select.py (best/median LLM answers, gcc/clang -O3, gcc -O2,
# OpenBLAS), with the extended Zen 2 events (harness/counters/bench.h): core counters of the thread (user mode), the L3 PMU
# of the core's CCX and the Data Fabric DRAM channels of the core's NUMA node. Same machine code as the main timings
# (the stripped-object hash is checked against the selection), same pinning and busy checks as perf_run.py.
# usage (supercomp01a, under the timing lock):
# LOCK: the lock file every timing job holds; OUT: output directory of the counter session
#   flock $LOCK python3 scripts/time/counters_measure.py --sel $OUT/selection.json \
#       --out $OUT/perf [--reps 2] [--core 20] [--no-pad]
# --test: allow another host (prototype; numbers not comparable)
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import json
import os
import platform
import random
import subprocess
import sys
import time

import perf_run  # noqa: E402
from paths import COUNTERS_H  # noqa: E402
from perf_run import (KERNELS, MAX_TRIES, SIZES, TIMING_INC, Builder, Machine, cpu_list, environment, final, function_name,  # noqa: E402
                      harness_id)

CTR_INC = COUNTERS_H
HOST = "supercomp01a.r-ccs27.riken.jp"
# Zen 2 (family 17h model 31h) raw events, PERF_TYPE_RAW = 4; generic ones: type 0 hardware, 3 hw-cache
CORE_GROUPS = {
    "A": [("cycles", 0, 0), ("instructions", 0, 1), ("branch_misses", 0, 5),
          ("l1d_miss", 3, 0x10000),              # L1-dcache-load-misses (kernel maps it to 0x60 umask 0xc8)
          ("l2_dc_miss", 4, 0x864),              # L2CacheReqStat LsRdBlkC: demand data reads that miss L2
          ("l2_pf_hit_l2", 4, 0xff70)],          # L2 prefetches that hit L2
    "B": [("cycles", 0, 0), ("instructions", 0, 1),
          ("fp_ops", 4, 0xff03),                 # retired SSE/AVX FLOPs (merge event, takes 2 counters)
          ("l2_pf_hit_l3", 4, 0xff71),           # L2 prefetches that miss L2 and hit L3
          ("l2_pf_miss_l3", 4, 0xff72)],         # L2 prefetches that miss L2 and L3
    "C": [("cycles", 0, 0), ("instructions", 0, 1),
          ("dram_demand", 4, 0x4843),            # LsRefillsFromSys: demand DC fills from DRAM (local + remote)
          ("dram_hwpf", 4, 0x485a),              # LsHwPfDcFill: L1 hardware-prefetch fills from DRAM
          ("fill_l2", 4, 0x0143),                # demand DC fills from local L2
          ("fill_l3", 4, 0x0243)],               # demand DC fills from local L3 / other cache in the CCX
}


def df_config(channel):
    code = 0x07 + 0x40 * channel                 # DramChannelDataController, umask 0x38: requests with 64 B data
    return (code & 0xff) | (0x38 << 8) | ((code >> 8) << 32)


def pmu(name):
    base = f"/sys/bus/event_source/devices/{name}"
    return int(open(f"{base}/type").read()), cpu_list(f"{base}/cpumask")


def uncore_cpus(core):
    l3_type, l3_mask = pmu("amd_l3")
    df_type, df_mask = pmu("amd_df")
    ccx = cpu_list(f"/sys/devices/system/cpu/cpu{core}/cache/index3/shared_cpu_list")
    pkg = lambda c: open(f"/sys/devices/system/cpu/cpu{c}/topology/physical_package_id").read().strip()
    l3_cpu = next(c for c in l3_mask if c in ccx)
    df_cpu = next(c for c in df_mask if pkg(c) == pkg(core))
    return l3_type, l3_cpu, df_type, df_cpu


def spec(events):
    return ",".join(f"{n}={t}/{hex(c)}" + (f"/{cpu}" if cpu is not None else "") for n, t, c, cpu in events)


class CounterBuilder(Builder):
    def __init__(self, out, match_layout=True):
        super().__init__(out)
        self.layout = {}
        self.match_layout = match_layout   # False: link as it comes (unmatched layout)

    # the main timings' objects, linked with the counter bench.h (harness/counters) instead of harness/common/timing/bench.h
    def exe(self, kernel, h):
        path = os.path.join(self.bin_dir, kernel, "ctr_" + harness_id(kernel), h)
        if os.path.exists(path):
            return path, ""
        if kernel not in self.harness:
            d = os.path.join(self.harness_dir, kernel)
            os.makedirs(d, exist_ok=True)
            bench, ref = os.path.join(d, "bench_ctr.o"), os.path.join(d, "ref.o")
            subprocess.run(["gcc", "-O2", "-I", CTR_INC, *TIMING_INC, "-c",
                            os.path.join(KERNELS, kernel, "bench.c"), "-o", bench], check=True, capture_output=True)
            subprocess.run(["gcc", "-O2", "-c", os.path.join(KERNELS, kernel, "ref.c"), "-o", ref], check=True)
            self.harness[kernel] = [bench, ref]
        os.makedirs(os.path.dirname(path), exist_ok=True)
        libs = self.libs.get(h, [])
        obj = os.path.join(self.obj_dir, h + ".o")
        # code layout: answers often have .text alignment 1, and their speed depends on the address modulo 64
        # (measured: up to 1.5x). Pad so that the program's entry point has the same address mod 64 as in the
        # perf_run.py binary (harness/common/timing/bench.h harness), whose timings the speed results use.
        want = self.entry(kernel, h, main=True)
        have = self.entry(kernel, h, main=False, pad=0)
        pad = (want - have) % 64 if self.match_layout and want is not None and have is not None else 0
        objs = [*self.harness[kernel], *([self.pad(pad)] if pad else []), obj]
        r = subprocess.run(["gcc", *objs, "-o", path, *libs, "-lm"], capture_output=True, text=True)
        got = self.address(path, function_name(kernel)) if r.returncode == 0 else None
        if self.match_layout and r.returncode == 0 and want is not None:
            if got is None or got % 64 != want % 64:
                return None, f"layout: entry {got} mod 64 != {want} mod 64"
        here = want if self.match_layout else got
        self.layout[kernel, h] = {"pad": pad, "entry_mod64": here % 64 if here is not None else None,
                                  "main_entry_mod64": want % 64 if want is not None else None}
        return (path, "") if r.returncode == 0 else (None, r.stderr[-2000:])

    def address(self, exe, name):
        for line in subprocess.run(["nm", exe], capture_output=True, text=True).stdout.splitlines():
            f = line.split()
            if len(f) == 3 and f[1] in "Tt" and f[2] == name:
                return int(f[0], 16)
        return None

    def entry(self, kernel, h, main, pad=0):
        # entry-point address of the program linked with the main harness (main=True) or the counter harness
        d = os.path.join(self.harness_dir, kernel)
        if main:
            bench = os.path.join(d, "bench_main.o")
            if not os.path.exists(bench):
                subprocess.run(["gcc", "-O2", *TIMING_INC, "-c",
                                os.path.join(KERNELS, kernel, "bench.c"), "-o", bench], check=True, capture_output=True)
            objs = [bench, os.path.join(d, "ref.o")]
        else:
            objs = list(self.harness[kernel])
        tmp = os.path.join(self.tmp, "layout")
        r = subprocess.run(["gcc", *objs, os.path.join(self.obj_dir, h + ".o"), "-o", tmp, *self.libs.get(h, []), "-lm"],
                           capture_output=True, text=True)
        return self.address(tmp, function_name(kernel)) if r.returncode == 0 else None

    def pad(self, n):
        path = os.path.join(self.harness_dir, f"pad{n}.o")
        if not os.path.exists(path):
            src = os.path.join(self.tmp, "pad.s")
            open(src, "w").write(f".text\n.skip {n}, 0x90\n.section .note.GNU-stack,\"\",@progbits\n")
            subprocess.run(["gcc", "-c", src, "-o", path], check=True)
        return path


def build(builder, s):
    if s["role"] != "baseline":
        return builder.answer(s["file"])
    if s["variant"] == "openblas":
        return builder.library(s["kernel"], "openblas")
    return builder.baseline(s["kernel"], s["variant"])


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--sel", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--core", type=int, default=20)
    p.add_argument("--reps", type=int, default=2)
    p.add_argument("--seed", type=int, default=5)
    p.add_argument("--only", nargs="*", help="only these kernels (test)")
    p.add_argument("--test", action="store_true")
    p.add_argument("--no-pad", action="store_true", help="link the objects without matching the entry point's address "
                   "mod 64 to the perf_run.py binaries")
    a = p.parse_args()
    if platform.node() != HOST and not a.test:
        sys.exit(f"not on {HOST}; use --test for a prototype run")
    os.makedirs(a.out, exist_ok=True)
    machine = Machine(a.core)
    os.sched_setaffinity(0, [c for c in os.sched_getaffinity(0)
                             if c not in cpu_list(f"/sys/devices/system/node/node{machine.node}/cpulist")]
                         or os.sched_getaffinity(0))
    builder = CounterBuilder(a.out, match_layout=not a.no_pad)
    log_path = os.path.join(a.out, "run.log")
    rows_path = os.path.join(a.out, "counters.jsonl")

    def log(msg):
        line = time.strftime("%Y-%m-%d %H:%M:%S ") + msg
        print(line, flush=True)
        with open(log_path, "a") as f:
            f.write(line + "\n")

    sel = [s for s in json.load(open(a.sel)) if not a.only or s["kernel"] in a.only]
    progs = {}
    for s in sel:
        h, err = build(builder, s)
        if h != s["hash"]:
            log(f"HASH MISMATCH {s['label']} {s['role']} {s['kernel']}: {h} != {s['hash']} {err or ''}")
            continue
        progs[s["kernel"], s["hash"]] = s
    log(f"{len(progs)} distinct programs of {len(sel)} selected")

    l3_type, l3_cpu, df_type, df_cpu = uncore_cpus(a.core)
    env = environment(a.core, machine.node)
    session = time.strftime("%Y%m%dT%H%M%S")
    env.update({"type": "env", "session": session, "l3_cpu": l3_cpu, "df_cpu": df_cpu})

    # which DRAM channels serve the core's node: stream dot (2 x 16 Mi doubles = 4.19 M lines, read once per call)
    dot = builder.exe("dot", builder.baseline("dot", "gcc-O2-v3")[0])[0]
    l3 = [("l3_miss", l3_type, 0x104, l3_cpu), ("l3_access", l3_type, 0xff04, l3_cpu)]
    counts = {}
    for half in (range(0, 4), range(4, 8)):
        os.environ["CTR_EVENTS"] = spec(l3 + [(f"df{c}", df_type, df_config(c), df_cpu) for c in half])
        r = machine.run(dot, "large")
        counts.update({k: v for k, v in r.get("counters", {}).items() if k.startswith("df")})
    lines = 2 * (16 << 20) * 8 / 64
    channels = sorted(int(k[2:]) for k, v in counts.items() if v and v > 0.25 * lines)
    total = sum(v for v in counts.values() if v)
    if not channels or len(channels) > 4:
        # memory interleaved over all channels (NPS1): the DF has 4 counters, so count channels 0-3 and scale by the
        # calibrated share of those channels in the total
        channels = [0, 1, 2, 3]
    scale = total / sum(counts[f"df{c}"] for c in channels)
    log(f"DRAM channels counted for node {machine.node}: {channels}, scale {scale:.4f} "
        f"({counts}, expected {lines:.3g} lines in total, counted {total:.4g})")
    env["df_channels"] = channels
    env["df_scale"] = scale
    env["df_calibration"] = counts
    with open(rows_path, "a") as f:
        f.write(json.dumps(env) + "\n")
    uncore = l3 + [(f"df{c}", df_type, df_config(c), df_cpu) for c in channels[:4]]

    if a.test:
        perf_run.MAX_TRIES = 1           # prototype host is shared: no retries, no warm-up
    else:
        perf_run.ONLY_KERNELS = {k for k, _ in progs}   # warm up with the kernels of the selection only
        perf_run.warm_up(builder, machine, log)
    rng = random.Random(a.seed)
    jobs = [(rep, g, key, size) for rep in range(1, a.reps + 1) for g in CORE_GROUPS for key in progs for size in SIZES]
    order = []
    for rep in range(1, a.reps + 1):     # each repetition in its own random order
        block = [j for j in jobs if j[0] == rep]
        rng.shuffle(block)
        order += block
    start = time.time()
    for i, (rep, g, (kernel, h), size) in enumerate(order, 1):
        s = progs[kernel, h]
        os.environ["CTR_EVENTS"] = spec([(n, t, c, None) for n, t, c in CORE_GROUPS[g]] + uncore)
        exe, err = builder.exe(kernel, h)
        attempt = 1
        while True:
            row = machine.run(exe, size) if exe else {"status": "link_fail", "detail": [err], "contended": False}
            row = {"type": "counters", "session": session, "time": time.time(), "host": env["host"], "core": a.core,
                   "harness": harness_id(kernel), "group": g, "rep": rep, "kernel": kernel, "size": size, "hash": h,
                   "label": s["label"], "role": s["role"], "try": attempt,
                   **builder.layout.get((kernel, h), {}), **row}
            with open(rows_path, "a") as f:
                f.write(json.dumps(row) + "\n")
            if final(row):
                break
            attempt += 1
            time.sleep(10)
        eta = (time.time() - start) / i * (len(order) - i)
        log(f"[{i}/{len(order)}] rep{rep} {g} {kernel} {size} {s['label']} {s['role']} {row['status']}"
            + (f" {row['med_ns'] / 1e6:.3f} ms" if row.get("med_ns") else "")
            + (" multiplexed" if row.get("multiplexed") else "") + (" contended" if row["contended"] else "")
            + f"  eta {eta / 60:.0f} min")
    log("done")


if __name__ == "__main__":
    main()
