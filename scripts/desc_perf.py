#!/usr/bin/env python3
# speed of passing answers relative to gcc -O2 -march=x86-64-v3 on ref.c, from the timings of perf_run.py
# geometric means weight kernels equally (geomean over kernels of the per-kernel geomean), 95% CI by bootstrap over kernels
# usage: python3 scripts/desc_perf.py RUN_DIR... [--perf results/perf] [--metric med|min] [--plots DIR] > report.md
# --library DIR: the library baselines (perf_run.py --libraries) come from another perf directory on the same host and
# core; LLM asm / library is then (asm speedup over gcc-O2-v3 in --perf) / (library speedup over gcc-O2-v3 in DIR)

import argparse
import collections
import csv
import json
import math
import os
import random
import re
import statistics
import subprocess
import sys

from desc_repair import CATEGORY, trajectories
from desc_thinking import auto_pairs, match
from desc_thinking import load as load_variants
from gen_desc import ROOT, load_records
from md import heading, table
from perf_run import BASELINES, MAX_TRIES, REFERENCE, SIZES, final, load_timings, valid_rows

LEVELS = ["L0", "L1", "L2", "L3"]
VARIANTS = ["gcc-O2-scalar", "gcc-O3-native", "gcc-O3-native-fastmath", "clang-O3-native", "hand"]
FORTRAN_VARIANTS = ["fortran-spark", "fortran-ni", "fortran-spark-asis", "fortran-ni-asis"]
LIBRARY_VARIANTS = ["openblas", "fftw"]
AS_FAST, WITHIN, SLOW = 0.98, 0.5, 0.1
COLORS = ["2A78D6", "EB6834", "1BAF7A", "EDA100", "E87BA4", "008300", "7A5BD6", "8C6D3F", "C3C2B7", "0D366B"]
ARITH_RE = re.compile(r"^(p?add|p?sub|p?mul|div|sqrt|fn?m(add|sub)|max|min|hadd|p?cmp|p?and|p?or|p?xor|ps[lr]|popcnt|"
                      r"pmax|pmin|blend|pblend)")
COUNTERS = ["cycles", "instructions", "branch_misses", "l1d_misses", "l2_misses"]
PREFIXES = {"rep", "repz", "repnz", "lock", "notrack", "bnd", "data16"}


def geomean(xs):
    xs = list(xs)
    return math.exp(sum(map(math.log, xs)) / len(xs)) if xs else float("nan")


def kernel_geomean(by_kernel):
    return geomean(geomean(v) for v in by_kernel.values() if v)


def bootstrap(by_kernel, stat, n=2000, seed=0):
    kernels = sorted(k for k, v in by_kernel.items() if v)
    if not kernels:
        return float("nan"), float("nan"), float("nan")
    rng = random.Random(seed)
    values = []
    for _ in range(n):
        sample = collections.defaultdict(list)
        for i, k in enumerate(rng.choices(kernels, k=len(kernels))):
            sample[k, i] = by_kernel[k]
        values.append(stat(sample))
    values.sort()
    return stat({k: by_kernel[k] for k in kernels}), values[int(0.025 * n)], values[int(0.975 * n)]


def fmt_ci(ci, unit="x"):
    est, lo, hi = ci
    return "-" if math.isnan(est) else f"{est:.2f}{unit} [{lo:.2f}, {hi:.2f}]"


def pct(k, n):
    return f"{100 * k / n:.0f}%" if n else "-"


def fmt_time(ns):
    return "-" if ns is None else f"{ns / 1e6:.3g} ms" if ns >= 1e5 else f"{ns / 1e3:.3g} us"


def simd_profile(obj):
    counts = collections.Counter()
    for line in subprocess.run(["objdump", "-d", "--no-show-raw-insn", obj], capture_output=True, text=True).stdout.splitlines():
        parts = line.split("\t")
        if len(parts) < 2 or not parts[0].strip().endswith(":"):
            continue
        words = parts[1].split(None, 1)
        if not words:
            continue
        mnemonic, ops = words[0], words[1] if len(words) > 1 else ""
        if mnemonic in PREFIXES and ops:
            mnemonic, _, ops = ops.partition(" ")
        counts["instructions"] += 1
        vector = "%xmm" in ops or "%ymm" in ops
        if "%ymm" in ops:
            counts["ymm"] += 1
        if mnemonic.startswith(("vfmadd", "vfmsub", "vfnmadd", "vfnmsub")):
            counts["fma"] += 1
        base = mnemonic[1:] if mnemonic.startswith("v") else mnemonic
        regs = re.findall(r"%[xy]mm\d+", ops)
        zeroing = base.startswith(("xor", "pxor")) and len(regs) >= 2 and len(set(regs)) == 1
        if not vector or zeroing or not ARITH_RE.match(base):
            continue
        if "%ymm" not in ops and base.endswith(("sd", "ss")):
            counts["scalar"] += 1
        else:
            counts["packed"] += 1
    arith = counts["packed"] + counts["scalar"]
    return {"instructions": counts["instructions"], "ymm": counts["ymm"], "fma": counts["fma"],
            "packed": counts["packed"], "scalar": counts["scalar"], "packed_share": counts["packed"] / arith if arith else 0.0}


class Data:
    def __init__(self, perf, metric, host=None, core=None):
        self.metric = metric + "_ns"
        rows = load_timings(perf)
        envs = [r for r in rows if r.get("type") == "env"]
        self.env = envs[-1] if envs else {}
        host = host or self.env.get("host")
        core = self.env.get("core") if core is None else core
        self.envs = [e for e in envs if (e["host"], e["core"]) == (host, core)]
        self.rows = [r for r in valid_rows(rows) if (r["host"], r["core"]) == (host, core)]
        current = {(r["hash"], r["kernel"], r["harness"]) for r in self.rows}
        self.all_rows = [r for r in rows if r.get("type") == "timing" and (r["host"], r["core"]) == (host, core)
                         and (r["hash"], r["kernel"], r.get("harness")) in current]
        self.programs = [json.loads(l) for l in open(os.path.join(perf, "programs.jsonl"))]
        self.obj_dir = os.path.join(perf, "code", "obj")
        self.job = {}
        for r in self.rows:
            if r["role"] == "job" and final(r):
                self.job[r["hash"], r["kernel"], r["size"]] = r
        good = lambda r: r["status"] == "ok" and not r["contended"]
        self.base_hash = {(p["kernel"], p["variant"]): p["hash"] for p in self.programs if p["run"] == "baseline"}
        series, counts = collections.defaultdict(list), collections.defaultdict(list)
        for r in self.rows:
            if r["role"] in ("baseline", "canary", "baseline_end") and good(r):
                series[r["hash"], r["kernel"], r["size"]].append(r[self.metric])
                counts[r["hash"], r["kernel"], r["size"]].append(r.get("counters") or {})
        self.base_series = series
        self.base, self.base_counts = {}, {}
        for (kernel, variant), h in self.base_hash.items():
            for size in SIZES:
                xs = series.get((h, kernel, size))
                self.base[kernel, variant, size] = statistics.median(xs) if xs else None
                self.base_counts[kernel, variant, size] = {
                    n: statistics.median(vs) for n in COUNTERS
                    if (vs := [c[n] for c in counts.get((h, kernel, size), []) if c.get(n) is not None])}
        self.profiles = {}

    def ref(self, kernel, size):
        return self.base[kernel, REFERENCE, size]

    def status(self, h, kernel, size):
        r = self.job.get((h, kernel, size))
        return r["status"] if r else "missing"

    def speedup(self, h, kernel, size):
        r = self.job.get((h, kernel, size))
        ref = self.ref(kernel, size)
        return ref / r[self.metric] if r and r["status"] == "ok" and ref else None

    def counts(self, h, kernel, size):
        r = self.job.get((h, kernel, size))
        return r.get("counters") if r and r["status"] == "ok" else None

    def profile(self, h):
        if h not in self.profiles:
            self.profiles[h] = simd_profile(os.path.join(self.obj_dir, h + ".o"))
        return self.profiles[h]


def group_label(run, model):
    return f"{model.split('/')[-1]} ({run})"


def cells_of(run_dirs, data):
    index = {(p["run"], p["cell"]): p for p in data.programs}
    cells = []
    for run_dir in run_dirs:
        run = os.path.basename(os.path.normpath(run_dir))
        for rounds in trajectories(load_records(run_dir)).values():
            if rounds[0]["stage"] == "no_answer":
                continue
            last = rounds[-1]
            p = index.get((run, last["cell"])) if last["stage"] == "pass" else None
            cell = {"run": run, "model": last["model"], "group": group_label(run, last["model"]), "kernel": last["kernel"],
                    "level": last["level"], "repeat": last["repeat"], "round": last["round"], "passed": last["stage"] == "pass",
                    "first_try": rounds[0]["stage"] == "pass", "hash": p and p["hash"], "lang": p and p["lang"]}
            for size in SIZES:
                cell[size] = data.speedup(cell["hash"], cell["kernel"], size) if cell["hash"] else None
                cell[size + "_status"] = data.status(cell["hash"], cell["kernel"], size) if cell["hash"] else None
                cell[size + "_counts"] = data.counts(cell["hash"], cell["kernel"], size) if cell["hash"] else None
            cells.append(cell)
    return cells


def by_kernel(cells, size, value=None):
    out = collections.defaultdict(list)
    for c in cells:
        v = value(c) if value else c[size]
        if v:
            out[c["kernel"]].append(v)
    return out


def timed(c):
    return c["hash"] and all(c[s + "_status"] == "ok" for s in SIZES)


def fast(c, size=None):
    sizes = [size] if size else SIZES
    return c["passed"] and timed(c) and all(c[s] >= WITHIN for s in sizes)


def section_setup(data):
    heading("Setup")
    e = data.env
    table(["host", "core", "NUMA node", "CPU", "microcode", "kernel", "gcc", "clang", "THP", "boost", "governor"],
          [[e.get(k) for k in ("host", "core", "node", "cpu", "microcode", "kernel", "gcc", "clang", "thp", "boost",
                               "governor")]])
    jobs = [r for r in data.all_rows if r["role"] == "job"]
    retried = collections.Counter((r["hash"], r["kernel"], r["size"]) for r in jobs if r["contended"])
    forced = sum(1 for r in data.job.values() if r["contended"])
    drift = []
    for (h, k, s), xs in data.base_series.items():
        if (k, REFERENCE) in data.base_hash and data.base_hash[k, REFERENCE] == h and len(xs) > 1:
            m = statistics.median(xs)
            drift += [abs(x / m - 1) for x in xs]
    rechecks = [r for r in data.rows if r["role"] == "recheck" and r["status"] == "ok"]
    rows = [["sessions", len(data.envs)], ["timing processes", len(data.all_rows)],
            ["answer measurements (final)", len(data.job)],
            ["measurements repeated because a neighbour core was busy", len(retried)],
            [f"accepted although contended after {MAX_TRIES} tries", forced],
            ["metric", data.metric[:-3] + " over the samples of one process"]]
    if drift:
        rows.append([f"{REFERENCE} repeated during the run: median / max deviation from its median",
                     f"{100 * statistics.median(drift):.2f}% / {100 * max(drift):.2f}% ({len(drift)} measurements)"])
    if rechecks:
        rows.append(["re-measured from earlier sessions", len(rechecks)])
    table(["", ""], rows)


def section_baselines(data, kernels):
    heading(f"Baselines: time of {REFERENCE} and speedup of the others over it")
    for size in SIZES:
        rows = []
        for k in kernels:
            ref = data.ref(k, size)
            prof = data.profile(data.base_hash[k, REFERENCE]) if data.base_hash.get((k, REFERENCE)) else {}
            rows.append([k, fmt_time(ref), "vectorised" if prof.get("packed") else "scalar"] +
                        [f"{ref / data.base[k, v, size]:.2f}x" if ref and data.base.get((k, v, size)) else "-"
                         for v in VARIANTS])
        print(f"**{size}**\n")
        table(["kernel", REFERENCE, "gcc O2 code"] + VARIANTS, rows)


def section_wrong(cells):
    heading("Passing cells that are wrong, crash or time out at the benchmark sizes")
    bad = [c for c in cells if c["passed"] and c["hash"] and any(c[s + "_status"] not in ("ok", "missing") for s in SIZES)]
    groups = sorted({c["group"] for c in cells})
    rows = []
    for g in groups:
        mine = [c for c in cells if c["group"] == g and c["passed"]]
        b = [c for c in bad if c["group"] == g]
        rows.append([g, len(mine), len(b), pct(len(b), len(mine))] +
                    [sum(any(c[s + "_status"] == st for s in SIZES) for c in b) for st in ("wrong_large", "crash", "timeout")])
    table(["model (run)", "passing cells", "not ok at benchmark sizes", "share", "wrong", "crash", "timeout"], rows)
    if bad:
        print("<details><summary>cells</summary>\n")
        table(["model (run)", "kernel", "level", "repeat", "round", "small", "large"],
              [[c["group"], c["kernel"], c["level"], c["repeat"], c["round"], c["small_status"], c["large_status"]]
               for c in sorted(bad, key=lambda c: (c["group"], c["kernel"], c["level"], c["repeat"]))])
        print("</details>\n")


def speed_rows(groups):
    rows = []
    for label, cs in groups:
        for size in SIZES:
            t = [c for c in cs if c["passed"] and c["hash"] and c[size + "_status"] != "missing"]
            ok = [c for c in t if c[size]]
            timeouts = sum(c[size + "_status"] == "timeout" for c in t)
            rows.append([label, size, len(t), fmt_ci(bootstrap(by_kernel(ok, size), kernel_geomean)),
                         pct(sum(c[size] >= AS_FAST for c in ok), len(t)), pct(sum(c[size] >= WITHIN for c in ok), len(t)),
                         pct(sum(c[size] < SLOW for c in ok) + timeouts, len(t))])
    return rows


SPEED_HEADER = ["", "size", "passing cells timed", "geomean speedup [95% CI]", "as fast as gcc (>= 0.98x)",
                "within 2x", "> 10x slower (incl. timeouts)"]


def section_speed(cells):
    heading(f"Speedup over {REFERENCE} per model")
    groups = sorted({c["group"] for c in cells})
    table(["model (run)"] + SPEED_HEADER[1:], speed_rows([(g, [c for c in cells if c["group"] == g]) for g in groups]))
    heading("Speedup per model and level")
    rows = []
    for g in groups:
        for level in LEVELS:
            rows += [[r[0], level] + r[1:] for r in speed_rows([(g, [c for c in cells if c["group"] == g and c["level"] == level])])]
    table(["model (run)", "level"] + SPEED_HEADER[1:], rows)
    heading("Speedup per kernel category (all models)")
    asm = [c for c in cells if c["lang"] == "asm"]
    cats = sorted({CATEGORY[c["kernel"]] for c in cells})
    table(["category"] + SPEED_HEADER[1:], speed_rows([(cat, [c for c in asm if CATEGORY[c["kernel"]] == cat]) for cat in cats]))


def ratio_ci(pairs_by_kernel):
    return bootstrap(pairs_by_kernel, lambda bk: geomean(geomean(a for a, _ in v) / geomean(b for _, b in v)
                                                         for v in bk.values() if v))


def section_relative(cells, data):
    heading("LLM asm vs other code: geomean of per-kernel ratios [95% CI]")
    print("Ratios > 1 mean the LLM asm is faster. Kernels where both sides have timed code.\n")
    asm = [c for c in cells if c["lang"] == "asm"]
    c_cells = [c for c in cells if c["lang"] == "c"]
    rows = []
    for g in sorted({c["group"] for c in asm}):
        mine = [c for c in asm if c["group"] == g]
        model = mine[0]["model"]
        for size in SIZES:
            row = [g, size]
            other = [c for c in c_cells if c["model"] == model]
            if other:
                a, b = by_kernel(mine, size), by_kernel(other, size)
                row.append(fmt_ci(ratio_ci({k: [(geomean(a[k]), geomean(b[k]))] for k in a if k in b})))
            else:
                row.append("-")
            for v in ("hand", "gcc-O3-native", "gcc-O3-native-fastmath", "clang-O3-native"):
                a = by_kernel(mine, size)
                pairs = {k: [(geomean(xs), data.ref(k, size) / data.base[k, v, size])] for k, xs in a.items()
                         if data.base.get((k, v, size)) and data.ref(k, size)}
                row.append(fmt_ci(ratio_ci(pairs)))
            rows.append(row)
    table(["asm model (run)", "size", "vs same model's C (gcc O2 v3)", "vs hand.S", "vs gcc O3 native",
           "vs gcc O3 native fast-math", "vs clang O3 native"], rows)


def section_fortran(cells, data, kernels):
    kernels = [k for k in kernels if any((k, v) in data.base_hash for v in FORTRAN_VARIANTS)]
    if not kernels:
        return
    heading(f"Fortran baselines: speedup over {REFERENCE}")
    print("The original Flash-X routines (Spark; NewImpl where it agrees with Spark) built with FFLAGS_OPT and called "
          "through hydro/fortran_shim.c. fortran-spark and fortran-ni keep the Flash-X arrays between calls and copy the "
          "read-only pencil into them once (in/out state on every call); the -asis variants are the verification "
          "wrappers, which allocate the arrays and copy the pencil on every call. Values < 1: slower than gcc on ref.c.\n")
    for size in SIZES:
        rows = [[k, fmt_time(data.ref(k, size))] +
                [f"{data.ref(k, size) / data.base[k, v, size]:.2f}x" if data.ref(k, size) and data.base.get((k, v, size))
                 else "-" for v in FORTRAN_VARIANTS] for k in kernels]
        print(f"**{size}**\n")
        table(["kernel", REFERENCE] + FORTRAN_VARIANTS, rows)
    heading("LLM asm vs the Fortran: geomean of per-kernel ratios [95% CI]")
    print("Ratios > 1 mean the LLM asm is faster than the Flash-X routine. Kernels with a Fortran baseline.\n")
    asm = [c for c in cells if c["lang"] == "asm" and c["kernel"] in kernels]
    rows = []
    for g in sorted({c["group"] for c in asm}):
        for size in SIZES:
            a = by_kernel([c for c in asm if c["group"] == g], size)
            row = [g, size]
            for v in FORTRAN_VARIANTS[:2]:
                pairs = {k: [(geomean(xs), data.ref(k, size) / data.base[k, v, size])] for k, xs in a.items()
                         if data.base.get((k, v, size)) and data.ref(k, size)}
                row += [fmt_ci(ratio_ci(pairs)), len(pairs)]
            rows.append(row)
    table(["asm model (run)", "size", "vs Spark Fortran", "kernels", "vs NewImpl Fortran", "kernels"], rows)


def section_library(cells, data, lib, kernels):
    # kernels with a library baseline in lib, also those that --perf has no baselines for (e.g. cholesky, lu, fft)
    kernels = sorted({k for k in set(kernels) | {k for k, _ in lib.base_hash}
                      if any((k, v) in lib.base_hash for v in LIBRARY_VARIANTS)})
    if not kernels:
        return
    variants = [v for v in LIBRARY_VARIANTS if any((k, v) in lib.base_hash for k in kernels)]
    heading(f"Library baselines: speedup over {REFERENCE}")
    print("The kernel computed by an expert library through kernels/desc/common/blas_shim.c (openblas: OpenBLAS "
          "serial build, CBLAS row-major, its LAPACK for cholesky and lu) or kernels/desc/common/fftw_shim.c (fftw: "
          "FFTW 3, plan made outside the timed calls); kernels that are several BLAS operations call them in the "
          "order of ref.c.")
    if lib is not data:
        d = [lib.ref(k, s) / data.base[k, REFERENCE, s] - 1 for k in kernels for s in SIZES
             if lib.ref(k, s) and data.base.get((k, REFERENCE, s))]
        print(f"Measured in a separate session; the ratios below go through {REFERENCE} of each session, which differs "
              f"between the sessions by median {100 * statistics.median(d):+.2f}%, max |dev| "
              f"{100 * max(map(abs, d)):.2f}% ({len(d)} kernel sizes).")
    print()
    for size in SIZES:
        rows = [[k, fmt_time(lib.ref(k, size))] +
                [f"{lib.ref(k, size) / lib.base[k, v, size]:.2f}x" if lib.ref(k, size) and lib.base.get((k, v, size))
                 else "-" for v in variants] for k in kernels]
        print(f"**{size}**\n")
        table(["kernel", REFERENCE] + variants, rows)
    heading("LLM asm vs the libraries: geomean of per-kernel ratios [95% CI]")
    print("Ratios > 1 mean the LLM asm is faster than the library. Kernels with a library baseline.\n")
    asm = [c for c in cells if c["lang"] == "asm" and c["kernel"] in kernels]
    variants = [v for v in variants if any((c["kernel"], v) in lib.base_hash for c in asm)]
    rows = []
    for g in sorted({c["group"] for c in asm}):
        for size in SIZES:
            a = by_kernel([c for c in asm if c["group"] == g], size)
            row = [g, size]
            for v in variants:
                pairs = {k: [(geomean(xs), lib.ref(k, size) / lib.base[k, v, size])] for k, xs in a.items()
                         if lib.base.get((k, v, size)) and lib.ref(k, size)}
                row += [fmt_ci(ratio_ci(pairs)), len(pairs)]
            rows.append(row)
    table(["asm model (run)", "size"] + [x for v in variants for x in (f"vs {v}", "kernels")], rows)


def section_thinking(run_dirs, cells):
    variants = load_variants(run_dirs)
    pairs = auto_pairs(variants)
    if not pairs:
        return
    index = {(c["run"], c["model"], c["kernel"], c["level"], c["repeat"]): c for c in cells}
    heading("Reasoning on vs off: speed of cells where both pass (on / off) and pass-and-within-2x")
    rows = []
    for off, on in pairs:
        matched = []
        for a, b in match(variants[off], variants[on]):
            ra, rb = a[-1], b[-1]
            ca = index.get((off[0], off[1], ra["kernel"], ra["level"], ra["repeat"]))
            cb = index.get((on[0], on[1], rb["kernel"], rb["level"], rb["repeat"]))
            if ca and cb:
                matched.append((ca, cb))
        if not matched:
            continue
        for size in SIZES:
            both = collections.defaultdict(list)
            for ca, cb in matched:
                if ca[size] and cb[size]:
                    both[ca["kernel"]].append((cb[size], ca[size]))
            fast_pairs = collections.defaultdict(list)
            for ca, cb in matched:
                fast_pairs[ca["kernel"]].append((fast(cb, size), fast(ca, size)))
            share = lambda bk, side: sum(p[side] for v in bk.values() for p in v) / max(sum(map(len, bk.values())), 1)
            diff = bootstrap(fast_pairs, lambda bk: 100 * (share(bk, 0) - share(bk, 1)))
            rows.append([group_label(*off), group_label(*on), size, len(matched), sum(map(len, both.values())),
                         fmt_ci(ratio_ci(both)), pct(sum(p[1] for v in fast_pairs.values() for p in v), len(matched)),
                         pct(sum(p[0] for v in fast_pairs.values() for p in v), len(matched)),
                         f"{diff[0]:+.0f} pts [{diff[1]:+.0f}, {diff[2]:+.0f}]"])
    table(["off", "on", "size", "matched cells", "both pass and timed", "speed on / off [95% CI]",
           "pass & within 2x, off", "pass & within 2x, on", "on - off [95% CI]"], rows)


def section_repair(cells):
    heading("First-try passes vs passes after repair (speed of the final passing code)")
    print("Ratio > 1: first-try code is faster. Kernels where a model has both kinds of passes.\n")
    rows = []
    for g in sorted({c["group"] for c in cells}):
        mine = [c for c in cells if c["group"] == g and c["passed"]]
        for size in SIZES:
            first = by_kernel([c for c in mine if c["round"] == 0], size)
            later = by_kernel([c for c in mine if c["round"] > 0], size)
            pairs = {k: [(geomean(first[k]), geomean(later[k]))] for k in first if k in later}
            rows.append([g, size, sum(map(len, first.values())), sum(map(len, later.values())), len(pairs),
                         fmt_ci(bootstrap(first, kernel_geomean)), fmt_ci(bootstrap(later, kernel_geomean)),
                         fmt_ci(ratio_ci(pairs))])
    table(["model (run)", "size", "first-try passes timed", "repaired passes timed", "kernels with both",
           "geomean first try", "geomean repaired", "first / repaired"], rows)


def section_combined(cells):
    heading("Combined measure: passes and is within 2x of gcc at both sizes (share of all answered cells)")
    rows = []
    for g in sorted({c["group"] for c in cells}):
        mine = [c for c in cells if c["group"] == g]
        bk = collections.defaultdict(list)
        for c in mine:
            bk[c["kernel"]].append(c)
        rate = lambda pred: (lambda b: 100 * sum(bool(pred(c)) for v in b.values() for c in v) / max(sum(map(len, b.values())), 1))
        first = lambda c: c["first_try"] and fast(c)
        rows.append([g, len(mine), pct(sum(c["first_try"] for c in mine), len(mine)),
                     fmt_ci(bootstrap(bk, rate(first)), "%"), pct(sum(c["passed"] for c in mine), len(mine)),
                     fmt_ci(bootstrap(bk, rate(fast)), "%")])
    table(["model (run)", "cells", "pass, first try", "pass & within 2x, first try [95% CI]", "pass, after repair",
           "pass & within 2x, after repair [95% CI]"], rows)


def section_simd(cells, data):
    heading("Static SIMD profile of the passing code (disassembly of the timed object)")
    print("packed share = packed / (packed + scalar) vector arithmetic instructions (add, mul, FMA, ...), static count; "
          "vectorised code keeps a scalar remainder loop, so gcc -O3 lands at 0.4-0.5. "
          "Integer kernels without vector arithmetic count as 0.\n")
    rows = []
    timed_cells = [c for c in cells if c["passed"] and c["hash"]]
    for g in sorted({c["group"] for c in timed_cells}):
        mine = [c for c in timed_cells if c["group"] == g]
        profs = [data.profile(c["hash"]) for c in mine]
        vec = [c for c, p in zip(mine, profs) if p["packed"]]
        scal = [c for c, p in zip(mine, profs) if not p["packed"]]
        rows.append([g, len(mine), pct(sum(p["ymm"] > 0 for p in profs), len(mine)),
                     pct(sum(p["fma"] > 0 for p in profs), len(mine)),
                     f"{statistics.mean(p['packed_share'] for p in profs):.2f}", pct(len(vec), len(mine))] +
                    [fmt_ci(bootstrap(by_kernel(sub, s), kernel_geomean)) for s in SIZES for sub in (vec, scal)])
    table(["model (run)", "programs", "use ymm", "use FMA", "mean packed share", "vectorised (any packed arithmetic)",
           "small: vectorised", "small: scalar only", "large: vectorised", "large: scalar only"], rows)
    heading("Speedup by packed share (all LLM code, kernels with floating-point vector work)")
    bins = [(0, 0.01, "0"), (0.01, 0.5, "0-0.5"), (0.5, 0.99, "0.5-0.99"), (0.99, 1.01, "1")]
    rows = []
    for lo, hi, label in bins:
        sub = [c for c in timed_cells if lo <= data.profile(c["hash"])["packed_share"] < hi]
        rows.append([label, len(sub)] + [fmt_ci(bootstrap(by_kernel(sub, s), kernel_geomean)) for s in SIZES])
    table(["packed share", "programs", "geomean speedup small", "geomean speedup large"], rows)


def counter_factors(c, data, size):
    mine, ref = c[size + "_counts"], data.base_counts[c["kernel"], REFERENCE, size]
    if not c[size] or not mine or any(mine.get(n) is None or ref.get(n) is None for n in COUNTERS):
        return None
    ipc = lambda x: x["instructions"] / x["cycles"]
    f = {"instructions": ref["instructions"] / mine["instructions"], "ipc": ipc(mine) / ipc(ref)}
    f["clock"] = c[size] / (f["instructions"] * f["ipc"])
    f.update({n: (mine[n] + 1) / (ref[n] + 1) for n in ("l1d_misses", "l2_misses", "branch_misses")})
    return f


def section_counters(cells, data):
    heading(f"Hardware counters: where the speedup over {REFERENCE} comes from")
    print("speedup = instruction factor x IPC factor x clock factor, with instruction factor = gcc instructions / LLM "
          "instructions (> 1: fewer instructions) and IPC factor = LLM instructions per cycle / gcc's. The clock factor "
          "should be 1; it checks that the time-based speedup matches the cycle-based one. Misses are LLM / gcc per call "
          "((x + 1) / (gcc + 1)); > 1 means more misses. User-mode counts, median over the samples of one process.\n")
    timed_cells = [c for c in cells if c["passed"] and c["hash"]]
    rows = []
    for g in sorted({c["group"] for c in timed_cells}):
        mine = [c for c in timed_cells if c["group"] == g]
        for size in SIZES:
            fs = {id(c): f for c in mine if (f := counter_factors(c, data, size))}
            sub = [c for c in mine if id(c) in fs]
            value = lambda n: by_kernel(sub, size, lambda c: fs[id(c)][n])
            slow = [c for c in sub if c[size] < WITHIN]
            rows.append([g, size, len(sub), fmt_ci(bootstrap(by_kernel(sub, size), kernel_geomean)),
                         fmt_ci(bootstrap(value("instructions"), kernel_geomean)),
                         fmt_ci(bootstrap(value("ipc"), kernel_geomean)), f"{kernel_geomean(value('clock')):.3f}",
                         f"{kernel_geomean(value('l1d_misses')):.2f}x", f"{kernel_geomean(value('l2_misses')):.2f}x",
                         f"{kernel_geomean(value('branch_misses')):.2f}x",
                         pct(sum(fs[id(c)]["instructions"] < WITHIN for c in slow), len(slow)) + f" of {len(slow)}"])
    table(["model (run)", "size", "programs", "speedup [95% CI]", "instruction factor [95% CI]", "IPC factor [95% CI]",
           "clock factor", "L1D misses", "L2 misses", "branch misses", "of the > 2x slower: > 2x the instructions"], rows)


def section_kernels(cells, data, kernels):
    heading("Appendix: per kernel and model (geomean speedup, [min, max])")
    groups = sorted({c["group"] for c in cells})
    for size in SIZES:
        rows = []
        for k in kernels:
            row = [k, fmt_time(data.ref(k, size))]
            for g in groups:
                xs = [c[size] for c in cells if c["group"] == g and c["kernel"] == k and c[size]]
                row.append(f"{geomean(xs):.2f} [{min(xs):.2f}, {max(xs):.2f}] n={len(xs)}" if xs else "-")
            rows.append(row)
        print(f"**{size}**\n")
        table(["kernel", REFERENCE] + groups, rows)


def boxes(values):
    q = statistics.quantiles(values, n=20, method="inclusive") if len(values) > 1 else [values[0]] * 19
    return {"lower whisker": q[0], "lower quartile": q[4], "median": q[9], "upper quartile": q[14],
            "upper whisker": q[18]}


def figures(cells, data, out):
    os.makedirs(out, exist_ok=True)
    groups = sorted({c["group"] for c in cells})
    colors = {g: f"c{i}" for i, g in enumerate(groups)}
    with open(os.path.join(out, "preamble.tex"), "w") as f:
        f.write("\\usepackage{pgfplots}\n\\usepgfplotslibrary{groupplots, statistics}\n\\pgfplotsset{compat=1.18}\n"
                + "".join(f"\\definecolor{{c{i}}}{{HTML}}{{{COLORS[i % len(COLORS)]}}}\n" for i in range(len(groups)))
                + "\\definecolor{inksecondary}{HTML}{52514E}\n\\definecolor{gridline}{HTML}{E1E0D9}\n"
                  "\\definecolor{baseline}{HTML}{C3C2B7}\n")
    with open(os.path.join(out, "speedup.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["run", "model", "kernel", "level", "repeat", "round", "lang", "hash", "speedup_small", "speedup_large",
                    "packed_share", "ymm", "fma"])
        for c in cells:
            if c["passed"] and c["hash"]:
                p = data.profile(c["hash"])
                w.writerow([c["run"], c["model"], c["kernel"], c["level"], c["repeat"], c["round"], c["lang"], c["hash"],
                            c["small"] or "", c["large"] or "", f"{p['packed_share']:.3f}", p["ymm"], p["fma"]])
    axis = ("axis lines*=left, axis line style={baseline}, tick style={baseline}, ymode=log, log basis y=10, "
            "ymajorgrids, grid style={gridline}, tick label style={font=\\scriptsize, text=inksecondary}, "
            "label style={font=\\footnotesize, text=inksecondary}, title style={font=\\footnotesize}")
    body = (f"\\begin{{tikzpicture}}\n\\begin{{groupplot}}[{axis}, group style={{group size=2 by 1, horizontal sep=1.2cm}},\n"
            f"  width=0.5\\linewidth, height=0.45\\linewidth, ylabel={{speedup over gcc -O2 (log)}},\n"
            f"  xtick={{{','.join(str(i + 1) for i in range(len(groups)))}}}, xticklabels={{{','.join('{' + g.replace('_', ' ') + '}' for g in groups)}}},\n"
            f"  xticklabel style={{rotate=40, anchor=east, font=\\tiny}}]\n")
    for size in SIZES:
        body += f"\\nextgroupplot[title={{{size} size}}]\n"
        for i, g in enumerate(groups):
            xs = [c[size] for c in cells if c["group"] == g and c[size]]
            if not xs:
                continue
            b = boxes(xs)
            body += (f"  \\addplot[boxplot prepared={{draw position={i + 1}, "
                     + ", ".join(f"{k}={v:.4g}" for k, v in b.items())
                     + f"}}, draw={colors[g]}, fill={colors[g]}!25] coordinates {{}};\n")
        body += f"  \\draw[inksecondary, dashed] (axis cs:0.5,1) -- (axis cs:{len(groups) + 0.5},1);\n"
    body += "\\end{groupplot}\n\\end{tikzpicture}\n"
    with open(os.path.join(out, "speedup_by_model.tex"), "w") as f:
        f.write(body)
    body = (f"\\begin{{tikzpicture}}\n\\begin{{groupplot}}[{axis}, group style={{group size=2 by 1, horizontal sep=1.2cm}},\n"
            f"  width=0.5\\linewidth, height=0.45\\linewidth, xmin=-0.05, xmax=1.05, xlabel={{packed share of vector arithmetic}},\n"
            f"  ylabel={{speedup over gcc -O2 (log)}}, legend style={{draw=none, font=\\tiny, at={{(0.02,0.98)}}, anchor=north west}}]\n")
    for size in SIZES:
        body += f"\\nextgroupplot[title={{{size} size}}]\n"
        for g in groups:
            pts = [(data.profile(c["hash"])["packed_share"], c[size]) for c in cells if c["group"] == g and c[size]]
            if pts:
                body += (f"  \\addplot[only marks, mark=*, mark size=0.8pt, draw={colors[g]}, fill={colors[g]}, opacity=0.5] "
                         f"coordinates {{{' '.join(f'({x:.3f},{y:.4g})' for x, y in pts)}}};\n")
                if size == SIZES[0]:
                    body += f"  \\addlegendentry{{{g.replace('_', ' ')}}}\n"
        body += "  \\draw[inksecondary, dashed] (axis cs:-0.05,1) -- (axis cs:1.05,1);\n"
    body += "\\end{groupplot}\n\\end{tikzpicture}\n"
    with open(os.path.join(out, "speedup_vs_simd.tex"), "w") as f:
        f.write(body)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("run_dirs", nargs="+")
    p.add_argument("--perf", default=os.path.join(ROOT, "results", "perf"))
    p.add_argument("--metric", choices=["med", "min"], default="med")
    p.add_argument("--plots")
    p.add_argument("--host")
    p.add_argument("--core", type=int)
    p.add_argument("--library")
    args = p.parse_args()
    data = Data(args.perf, args.metric, args.host, args.core)
    lib = Data(args.library, args.metric, args.host, args.core) if args.library else data
    if lib.env and (lib.env["host"], lib.env["core"]) != (data.env["host"], data.env["core"]):
        sys.exit(f"{args.library} was measured on {lib.env['host']} core {lib.env['core']}, not on the host and core of --perf")
    cells = cells_of(args.run_dirs, data)
    kernels = sorted({p["kernel"] for p in data.programs if p["run"] == "baseline"})

    section_setup(data)
    section_baselines(data, kernels)
    section_wrong(cells)
    section_speed(cells)
    section_relative(cells, data)
    section_fortran(cells, data, kernels)
    section_library(cells, data, lib, kernels)
    section_thinking(args.run_dirs, cells)
    section_repair(cells)
    section_combined(cells)
    section_simd(cells, data)
    section_counters(cells, data)
    section_kernels(cells, data, kernels)
    figures(cells, data, args.plots or os.path.join(args.perf, "plots"))


if __name__ == "__main__":
    main()
