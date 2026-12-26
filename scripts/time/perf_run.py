#!/usr/bin/env python3
# time passing answers of desc runs and the baselines with harness/kernels/*/bench.c, one pinned core, resumable
# programs are deduplicated by machine code (stripped object); results: OUT/programs.jsonl, OUT/timings.jsonl, OUT/run.log
# usage: python3 scripts/time/perf_run.py RUN_DIR... [--core 20] [--out data/timing/textbook]
#        python3 scripts/time/perf_run.py --estimate RUN_DIR...   count programs and estimate the time
#        python3 scripts/time/perf_run.py --selftest              baselines and hand.S pass both sizes, mutants are caught
#        python3 scripts/time/perf_run.py --stability             same binary measured repeatedly, also next to a busy neighbour
#        python3 scripts/time/perf_run.py --extra-programs FILE.jsonl --kernels K... --out DIR   time extra programs as
#            baselines (e.g. hand-transformed C): one JSON object per line, {"kernel", "variant", "file", "cmd"};
#            "cmd" is the compiler command (default: gcc C_FLAGS for .c, gcc for .S); C files define ref_<kernel>
#            like ref.c and are compiled with -Dref_<kernel>=<function>

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import collections
import glob
import hashlib
import json
import os
import platform
import random
import resource
import shutil
import signal
import statistics
import subprocess
import sys
import tempfile
import time

from desc_repair import trajectories
from gen_desc import C_FLAGS, KERNELS, load_records
from paths import ANSWERS, COMMON, HYDRO, TIMING_H, TIMING_SETS, code_file

SIZES = ["small", "large"]
BASELINES = {
    "gcc-O2-v3": ["gcc", "-O2", "-march=x86-64-v3"],
    "gcc-O2-scalar": ["gcc", "-O2", "-march=x86-64"],
    "gcc-O3-native": ["gcc", "-O3", "-march=native"],
    "gcc-O3-native-fastmath": ["gcc", "-O3", "-march=native", "-ffast-math"],
    "clang-O3-native": ["clang", "-O3", "-march=native"],
}
REFERENCE = "gcc-O2-v3"
# Fortran baselines of the hydro kernels: the original Flash-X routine, Spark or NewImpl, from the FFLAGS_OPT build of
# harness/hydro/build_oracle.sh, called through harness/hydro/fortran_shim.c; "-asis" uses the oracle wrappers (allocate and copy per call)
# mutants the benchmark input cannot reveal (their drivers catch them): the path they change is not taken on a
# realistic pencil, so --selftest reports them instead of failing
BENCH_BLIND = {
    ("ni_faceflux", "no_density_floor"): "the density floor (1e-12) is never reached",
    ("ni_flattening", "wrong_constant"): "no cell falls in the steepness band where the constant matters",
    ("spark_cfldt", "first_cell_skipped"): "the largest signal speed is not in cell 0",
    ("spark_cfldt", "no_dbl_max_for_zero"): "needs a pencil at rest with zero sound speed",
    ("spark_cfldt", "signed_velocity"): "the largest |u| is positive at the large size (caught at the small size)",
    ("spark_riemann", "vacuum_faces_not_zeroed"): "no near-vacuum faces",
    ("spark_shockdetect", "no_density_guard"): "the density guard (tiny = 1e-30) is never active",
    ("cholesky", "accepts_zero_pivot"): "the benchmark matrix is positive definite",
    ("cholesky", "zero_based_failure"): "the benchmark matrix is positive definite",
    ("lu", "stops_at_zero_pivot"): "the benchmark matrix has no zero pivot",
}
FORTRAN_LIB = os.path.join(HYDRO, "build", "O2", "liboracle.a")
FORTRAN = {"spark_flattening": ["spark"], "ni_flattening": ["ni"], "spark_faceflux": ["spark"], "ni_faceflux": ["ni"],
           **{k: ["spark", "ni"] for k in ("spark_weno", "spark_riemann", "spark_shockdetect", "spark_cfldt",
                                           "spark_rkupdate")}}
# library baselines (--libraries): the kernel computed by an expert library through a shim with the kernel's C signature
# in harness/common; variant: (shim, compile flags, link flags, kernels)
LIBRARIES = {"openblas": ("blas_shim.c", ["-I/usr/include/openblas"], ["-l:libopenblas.so.0"],
                          ["2mm", "3mm", "atax", "axpy", "bicg", "dot", "gemm", "gemver", "gesummv", "mvt", "nrm2",
                           "scal", "syrk", "trmm", "trmv", "cholesky", "lu"]),
             "fftw": ("fftw_shim.c", [], ["-l:libfftw3.so.3"], ["fft"])}
TIMEOUT, CPU_SECONDS, MEM_MB = 120, 300, 4000
MAX_TRIES, CANARY_EVERY, DRIFT, RECHECKS = 5, 50, 0.02, 50
WARMUP_SECONDS = 60
SIBLING_BUSY, NEIGHBOUR_BUSY, NODE_BUSY = 0.05, 0.10, 0.25
STRIP = ["--strip-all", "-R", ".comment", "-R", ".note.GNU-stack", "-R", ".note.gnu.property"]


# --kernels: restrict the kernels (baselines, selftest, canaries) to a group, so an out dir keeps its scope when it is
# extended from a worktree with more kernels: data/timing/textbook = textbook (24), data/timing/application = textbook and application (33),
# data/timing/library = all (37). Groups: textbook, hydro, library (CATEGORY in desc_repair.py), or kernel names.
ONLY_KERNELS = None


def kernels():
    found = sorted(os.path.basename(os.path.dirname(p)) for p in glob.glob(os.path.join(KERNELS, "*", "bench.c")))
    return [k for k in found if ONLY_KERNELS is None or k in ONLY_KERNELS]


def kernel_group(names):
    from desc_repair import CATEGORY
    out = set()
    for n in names:
        if n == "textbook":
            out |= {k for k, c in CATEGORY.items() if c not in ("hydro", "library")}
        elif n in ("hydro", "library"):
            out |= {k for k, c in CATEGORY.items() if c == n}
        else:
            out.add(n)
    return out


# the timing harness: common/timing holds bench.h and the check.h the timings were made with (the check.h of the
# commit before the held-out tests; the held-out code only takes effect with -DHELDOUT, so the timed binaries are the
# same either way, but the harness id of every timing row is computed from these files)
TIMING = TIMING_H
TIMING_INC = ["-I", TIMING, "-I", COMMON]


def harness_id(kernel):
    h = hashlib.sha256()
    for path in (os.path.join(KERNELS, kernel, "bench.c"), os.path.join(KERNELS, kernel, "ref.c"),
                 os.path.join(TIMING, "bench.h"), os.path.join(TIMING, "check.h")):
        h.update(open(path, "rb").read())
    return h.hexdigest()[:12]


def function_name(kernel):
    return json.load(open(os.path.join(KERNELS, kernel, "spec.json")))["name"]


def cpu_list(path):
    cpus = []
    for part in open(path).read().strip().split(","):
        lo, _, hi = part.partition("-")
        cpus += range(int(lo), int(hi or lo) + 1)
    return cpus


def topology(core):
    base = f"/sys/devices/system/cpu/cpu{core}"
    node = int(next(d for d in os.listdir(base) if d.startswith("node") and d[4:].isdigit())[4:])
    siblings = [c for c in cpu_list(f"{base}/topology/thread_siblings_list") if c != core]
    l3 = [c for c in cpu_list(f"{base}/cache/index3/shared_cpu_list") if c != core and c not in siblings]
    node_cpus = cpu_list(f"/sys/devices/system/node/node{node}/cpulist")
    others = [c for c in node_cpus if c != core and c not in siblings and c not in l3]
    return node, siblings, l3, others


def cpu_times():
    times = {}
    for line in open("/proc/stat"):
        f = line.split()
        if f[0].startswith("cpu") and f[0][3:].isdigit():
            v = list(map(int, f[1:]))
            times[int(f[0][3:])] = (sum(v), v[3] + v[4])
    return times


def busy(before, after, cpus):
    out = []
    for c in cpus:
        total = after[c][0] - before[c][0]
        out.append(0.0 if total <= 0 else 1 - (after[c][1] - before[c][1]) / total)
    return out


def tool(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True).stdout


def environment(core, node):
    cpuinfo = open("/proc/cpuinfo").read().splitlines()
    field = lambda key: next((l.split(":", 1)[1].strip() for l in cpuinfo if l.startswith(key)), None)
    read = lambda p: open(p).read().strip() if os.path.exists(p) else None
    return {"host": platform.node(), "core": core, "node": node, "cpu": field("model name"),
            "microcode": field("microcode"), "kernel": platform.release(),
            "gcc": tool("gcc", "--version").splitlines()[0], "as": tool("as", "--version").splitlines()[0],
            "clang": (tool("clang", "--version").splitlines() or [None])[0],
            "thp": read("/sys/kernel/mm/transparent_hugepage/enabled"),
            "boost": read("/sys/devices/system/cpu/cpufreq/boost"),
            "governor": read(f"/sys/devices/system/cpu/cpu{core}/cpufreq/scaling_governor")}


class Builder:
    def __init__(self, out):
        self.obj_dir = os.path.join(out, "code", "obj")
        self.bin_dir = os.path.join(out, "code", "bin")
        self.harness_dir = os.path.join(out, "code", "harness")
        for d in (self.obj_dir, self.bin_dir, self.harness_dir):
            os.makedirs(d, exist_ok=True)
        self.tmp = tempfile.mkdtemp(prefix="perf_build_")
        self.harness = {}
        self.gfortran = set()
        self.libs = {}

    def compile(self, cmd, src):
        tmp = os.path.join(self.tmp, "x.o")
        r = subprocess.run([*cmd, "-c", src, "-o", tmp], capture_output=True, text=True)
        if r.returncode:
            return None, r.stderr[-2000:]
        return self.store(tmp), ""

    def store(self, tmp, salt=b""):
        stripped = os.path.join(self.tmp, "s.o")
        subprocess.run(["objcopy", *STRIP, tmp, stripped], check=True)
        h = hashlib.sha256(open(stripped, "rb").read() + salt).hexdigest()[:16]
        obj = os.path.join(self.obj_dir, h + ".o")
        if not os.path.exists(obj):
            shutil.move(tmp, obj)
        return h

    def answer(self, path):
        return self.compile(["gcc", *C_FLAGS] if path.endswith(".c") else ["gcc"], path)

    def extra(self, e):
        path = e["file"]
        if path.endswith(".c"):
            cmd = [*e.get("cmd", ["gcc", *C_FLAGS]), f"-Dref_{e['kernel']}={function_name(e['kernel'])}"]
        else:
            cmd = e.get("cmd", ["gcc"])
        return self.compile(cmd, path)

    def baseline(self, kernel, variant):
        name = function_name(kernel)
        return self.compile([*BASELINES[variant], f"-Dref_{kernel}={name}"], os.path.join(KERNELS, kernel, "ref.c"))

    def fortran(self, kernel, variant):
        if not os.path.exists(FORTRAN_LIB):
            return None, f"{FORTRAN_LIB} missing (harness/hydro/fetch_sources.sh, harness/hydro/build_oracle.sh)"
        flags = [f"-DK_{kernel}"] + ["-DNI"] * ("-ni" in variant) + ["-DASIS"] * variant.endswith("-asis")
        shim, tmp = os.path.join(self.tmp, "shim.o"), os.path.join(self.tmp, "x.o")
        for cmd in (["gcc", "-O2", *flags, "-c", os.path.join(HYDRO, "fortran_shim.c"), "-o", shim],
                    ["ld", "-r", shim, FORTRAN_LIB, "-o", tmp]):
            r = subprocess.run(cmd, capture_output=True, text=True)
            if r.returncode:
                return None, r.stderr[-2000:]
        h = self.store(tmp, f"{kernel} {variant}".encode())   # the stripped code does not name the entry point
        self.gfortran.add(h)
        return h, ""

    def library(self, kernel, variant):
        shim, cflags, lflags, _ = LIBRARIES[variant]
        tmp = os.path.join(self.tmp, "x.o")
        r = subprocess.run(["gcc", "-O2", *cflags, f"-DK_{kernel}", "-c", os.path.join(COMMON, shim), "-o", tmp],
                           capture_output=True, text=True)
        if r.returncode:
            return None, r.stderr[-2000:]
        h = self.store(tmp, f"{kernel} {variant}".encode())
        self.libs[h] = lflags
        return h, ""

    def exe(self, kernel, h):
        path = os.path.join(self.bin_dir, kernel, harness_id(kernel), h)
        if os.path.exists(path):
            return path, ""
        if kernel not in self.harness:
            d = os.path.join(self.harness_dir, kernel)
            os.makedirs(d, exist_ok=True)
            objs = []
            for src in ("bench.c", "ref.c"):
                obj = os.path.join(d, src[:-2] + ".o")
                subprocess.run(["gcc", "-O2", *TIMING_INC, "-c",
                                os.path.join(KERNELS, kernel, src), "-o", obj], check=True)
                objs.append(obj)
            self.harness[kernel] = objs
        os.makedirs(os.path.dirname(path), exist_ok=True)
        libs = ["-lgfortran"] if h in self.gfortran else self.libs.get(h, [])
        r = subprocess.run(["gcc", *self.harness[kernel], os.path.join(self.obj_dir, h + ".o"), "-o", path, *libs, "-lm"],
                           capture_output=True, text=True)
        return (path, "") if r.returncode == 0 else (None, r.stderr[-2000:])


def limits():
    resource.setrlimit(resource.RLIMIT_CPU, (CPU_SECONDS, CPU_SECONDS))
    resource.setrlimit(resource.RLIMIT_AS, (MEM_MB << 20, MEM_MB << 20))
    resource.setrlimit(resource.RLIMIT_FSIZE, (1 << 20, 1 << 20))


class Machine:
    def __init__(self, core):
        self.core = core
        self.node, self.siblings, self.l3, self.others = topology(core)

    def run(self, exe, size, check=False):
        cmd = ["taskset", "-c", str(self.core), "numactl", "--membind", str(self.node), exe, size]
        before, start = cpu_times(), time.time()
        try:
            p = subprocess.run(cmd + (["check"] if check else []), capture_output=True, text=True,
                               timeout=TIMEOUT, preexec_fn=limits)
            rc, out = p.returncode, p.stdout
        except subprocess.TimeoutExpired as e:
            rc, out = None, (e.stdout or b"").decode(errors="replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
        after = cpu_times()
        lines = out.strip().splitlines()
        row = {}
        if rc is None:
            row["status"] = "timeout"
        elif rc < 0:
            row["status"] = "crash"
            row["signal"] = signal.Signals(-rc).name
        elif lines and lines[-1].startswith("{"):
            row = json.loads(lines[-1])
        else:
            row["status"] = "error"
        if rc == -signal.SIGXCPU:
            row["status"] = "timeout"
        fails = [l for l in lines if ": fail " in l]
        if fails:
            row["detail"] = fails[:5]
        sib = busy(before, after, self.siblings)
        l3 = busy(before, after, self.l3)
        others = busy(before, after, self.others)
        row["busy_sibling"] = round(max(sib, default=0), 3)
        row["busy_l3"] = round(max(l3, default=0), 3)
        row["busy_node"] = round(max(others, default=0), 3)
        row["contended"] = (row["busy_sibling"] > SIBLING_BUSY or row["busy_l3"] > NEIGHBOUR_BUSY
                            or row["busy_node"] > NODE_BUSY)
        row["wall_s"] = round(time.time() - start, 2)
        return row


def warm_up(builder, machine, log, seconds=WARMUP_SECONDS):
    exes = [builder.exe(k, builder.baseline(k, REFERENCE)[0])[0] for k in kernels()]
    end, n = time.time() + seconds, 0
    while time.time() < end:
        machine.run(exes[n % len(exes)], SIZES[n // len(exes) % 2])
        n += 1
    log(f"warm-up: {n} discarded runs in {seconds} s")


def fortran_variants(kernel):
    return [f"fortran-{impl}{asis}" for impl in FORTRAN.get(kernel, []) for asis in ("", "-asis")]


def library_variants(kernel, libraries):
    return [v for v, (*_, ks) in LIBRARIES.items() if kernel in ks] if libraries else []


def answer_file(run_dir, r):
    # the program of record r: data/answers/<run>/ for the runs in the repository, else <run_dir>/code/ (a new run)
    run = os.path.basename(os.path.normpath(run_dir))
    if os.path.exists(os.path.join(ANSWERS, run, "manifest.csv")):
        return code_file(run, r["cell"], r["round"], r.get("asm_sha")) or code_file(run, r["cell"], r["round"])
    base = os.path.join(run_dir, "code", f"{r['cell']}.r{r['round']}")
    return next((base + e for e in (".S", ".c") if os.path.exists(base + e)), None)


def collect(run_dirs, builder, log, libraries=False, extras=()):
    rows = []
    for kernel in kernels():
        for variant in BASELINES:
            h, err = builder.baseline(kernel, variant)
            rows.append({"run": "baseline", "cell": f"{kernel}__{variant}", "kernel": kernel, "variant": variant,
                         "lang": "c", "hash": h, "build_error": err or None})
        h, err = builder.answer(os.path.join(KERNELS, kernel, "hand.S"))
        rows.append({"run": "baseline", "cell": f"{kernel}__hand", "kernel": kernel, "variant": "hand",
                     "lang": "asm", "hash": h, "build_error": err or None})
        for variant in fortran_variants(kernel):
            h, err = builder.fortran(kernel, variant)
            rows.append({"run": "baseline", "cell": f"{kernel}__{variant}", "kernel": kernel, "variant": variant,
                         "lang": "fortran", "hash": h, "build_error": err or None})
        for variant in library_variants(kernel, libraries):
            h, err = builder.library(kernel, variant)
            rows.append({"run": "baseline", "cell": f"{kernel}__{variant}", "kernel": kernel, "variant": variant,
                         "lang": "library", "hash": h, "build_error": err or None})
    for e in extras:
        if e["kernel"] not in kernels():
            continue
        h, err = builder.extra(e)
        rows.append({"run": "baseline", "cell": f"{e['kernel']}__{e['variant']}", "kernel": e["kernel"],
                     "variant": e["variant"], "lang": "c" if e["file"].endswith(".c") else "asm", "file": e["file"],
                     "cmd": e.get("cmd"), "extra": True, "hash": h, "build_error": err or None})
        if err:
            log(f"extra {e['kernel']} {e['variant']}: build failed: {err[:300]}")
    for run_dir in run_dirs:
        run = os.path.basename(os.path.normpath(run_dir))
        cells = trajectories(load_records(run_dir))
        passing = [rounds[-1] for rounds in cells.values() if rounds[-1]["stage"] == "pass"]
        log(f"{run}: {len(cells)} cells, {len(passing)} passing")
        for r in passing:
            path = answer_file(run_dir, r)
            h, err = builder.answer(path) if path else (None, "answer file missing")
            rows.append({"run": run, "run_dir": os.path.abspath(run_dir), "cell": r["cell"], "kernel": r["kernel"],
                         "level": r["level"], "model": r["model"], "repeat": r["repeat"], "round": r["round"],
                         "lang": "c" if path and path.endswith(".c") else "asm", "file": path, "hash": h,
                         "build_error": err or None})
    return rows


def save_programs(out, rows):
    path = os.path.join(out, "programs.jsonl")
    runs = {r["run"] for r in rows}
    old = [json.loads(l) for l in open(path)] if os.path.exists(path) else []
    keep = [r for r in old if r["run"] not in runs]
    with open(path + ".tmp", "w") as f:
        for r in keep + rows:
            f.write(json.dumps(r) + "\n")
    os.replace(path + ".tmp", path)


def load_timings(out):
    path = os.path.join(out, "timings.jsonl")
    return [json.loads(l) for l in open(path) if l.strip()] if os.path.exists(path) else []


def valid_rows(rows):
    dropped = {(r["session"], r["block"]) for r in rows if r.get("type") == "invalidate"}
    current = {k: harness_id(k) for k in kernels()}
    return [r for r in rows if r.get("type") == "timing" and (r["session"], r["block"]) not in dropped
            and r.get("harness") == current.get(r["kernel"])]


def final(r):
    return not r["contended"] or r["try"] >= MAX_TRIES


def estimate(jobs):
    per = collections.Counter()
    for kernel, size in ((k, s) for _, k, s in jobs):
        blas3 = kernel in ("gemm", "2mm", "3mm", "syrk", "trmm")
        per[kernel] += (15 if size == "large" else 2) if blas3 else (1.5 if size == "large" else 1)
    return sum(per.values())


def selftest(builder, machine, libraries=False):
    ok = True
    print("| kernel | program | small | large |\n|---|---|---|---|")
    for kernel in kernels():
        programs = [(v, builder.baseline(kernel, v)[0]) for v in BASELINES]
        programs.append(("hand", builder.answer(os.path.join(KERNELS, kernel, "hand.S"))[0]))
        programs += [(v, builder.fortran(kernel, v)[0]) for v in fortran_variants(kernel)]
        programs += [(v, builder.library(kernel, v)[0]) for v in library_variants(kernel, libraries)]
        for m in sorted(glob.glob(os.path.join(KERNELS, kernel, "mutants", "*.S"))):
            programs.append(("mutant " + os.path.basename(m)[:-2], builder.answer(m)[0]))
        for label, h in programs:
            exe, err = builder.exe(kernel, h) if h else (None, "build failed")
            status = [machine.run(exe, s, check=True)["status"] if exe else "build_fail" for s in SIZES]
            good = status[1] != "ok" if label.startswith("mutant") else status == ["ok", "ok"]
            blind = BENCH_BLIND.get((kernel, label[len("mutant "):])) if label.startswith("mutant") else None
            ok &= good or blind is not None
            print(f"| {kernel} | {label} | {status[0]} | {status[1]} |" +
                  ("" if good else f" not caught, expected: {blind}" if blind else " **BAD**"))
    print("\nall good" if ok else "\nFAILED")
    return ok


def stability(builder, machine, out, repeats=20):
    cases = [("axpy", "small"), ("axpy", "large"), ("gemm", "small"), ("dot", "large"), ("spmv", "large"),
             ("jacobi2d", "small")]
    exes = {k: builder.exe(k, builder.baseline(k, REFERENCE)[0])[0] for k, _ in cases}
    path = os.path.join(out, "stability.jsonl")

    def series(label, n):
        res = collections.defaultdict(list)
        for _ in range(n):
            for k, s in cases:
                r = machine.run(exes[k], s)
                res[k, s].append(r)
                with open(path, "a") as f:
                    f.write(json.dumps({"label": label, "kernel": k, "size": s, **r}) + "\n")
        return res

    def cv(x):
        return 100 * statistics.stdev(x) / statistics.mean(x)

    cold = series("cold", 1)
    warm_up(builder, machine, print)
    quiet = series("quiet", repeats)
    print(f"## Stability: {REFERENCE} build, {repeats} separate processes per case, core {machine.core}\n")
    print("| kernel | size | median ms | CV of median | CV of min | range of medians | contended runs |")
    print("|---|---|---|---|---|---|---|")
    for (k, s), rs in quiet.items():
        med, mn = [r["med_ns"] for r in rs], [r["min_ns"] for r in rs]
        print(f"| {k} | {s} | {statistics.mean(med) / 1e6:.4g} | {cv(med):.2f}% | {cv(mn):.2f}% | "
              f"{100 * (max(med) - min(med)) / min(med):.1f}% | {sum(r['contended'] for r in rs)} |")
    print("\n| kernel | size | first run before warm-up vs warm median |\n|---|---|---|")
    for (k, s), rs in cold.items():
        q = statistics.median(r["med_ns"] for r in quiet[k, s])
        print(f"| {k} | {s} | {100 * (rs[0]['med_ns'] / q - 1):+.1f}% |")
    hog = builder.exe("axpy", builder.baseline("axpy", REFERENCE)[0])[0]
    print("\n| neighbour load | kernel | size | median vs quiet | min vs quiet | flagged contended |")
    print("|---|---|---|---|---|---|")
    for label, cpu, size in [("SMT sibling, compute", machine.siblings[0], "small"),
                             ("same L3, memory stream", machine.l3[0], "large"),
                             ("same NUMA node, memory stream", machine.others[0], "large")]:
        load = subprocess.Popen(["bash", "-c", f"while :; do taskset -c {cpu} numactl --membind {machine.node} "
                                 f"{hog} {size} >/dev/null; done"], start_new_session=True)
        try:
            time.sleep(1)
            res = series(label, 3)
        finally:
            os.killpg(load.pid, signal.SIGTERM)
            load.wait()
        for (k, s), rs in res.items():
            q = quiet[k, s]
            med = statistics.median(r["med_ns"] for r in rs) / statistics.median(r["med_ns"] for r in q)
            mn = statistics.median(r["min_ns"] for r in rs) / statistics.median(r["min_ns"] for r in q)
            print(f"| {label} | {k} | {s} | {100 * (med - 1):+.1f}% | {100 * (mn - 1):+.1f}% | "
                  f"{sum(r['contended'] for r in rs)}/{len(rs)} |")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("runs", nargs="*")
    p.add_argument("--core", type=int, default=20)
    p.add_argument("--out", default=TIMING_SETS["textbook"])
    p.add_argument("--seed", type=int, default=1)
    p.add_argument("--estimate", action="store_true")
    p.add_argument("--selftest", action="store_true")
    p.add_argument("--stability", action="store_true")
    p.add_argument("--libraries", action="store_true", help="also time the LIBRARIES baselines")
    p.add_argument("--kernels", nargs="+", help="only these kernels or groups (textbook, hydro, library); default all")
    p.add_argument("--extra-programs", help="JSON lines of extra programs timed like baselines (see the usage above)")
    args = p.parse_args()
    global ONLY_KERNELS
    if args.kernels:
        ONLY_KERNELS = kernel_group(args.kernels)
    os.makedirs(args.out, exist_ok=True)
    machine = Machine(args.core)
    os.sched_setaffinity(0, [c for c in os.sched_getaffinity(0)
                             if c not in cpu_list(f"/sys/devices/system/node/node{machine.node}/cpulist")]
                         or os.sched_getaffinity(0))
    builder = Builder(args.out)
    if args.selftest:
        sys.exit(0 if selftest(builder, machine, args.libraries) else 1)
    if args.stability:
        return stability(builder, machine, args.out)

    log_path = os.path.join(args.out, "run.log")

    def log(msg):
        line = time.strftime("%Y-%m-%d %H:%M:%S ") + msg
        print(line, flush=True)
        with open(log_path, "a") as f:
            f.write(line + "\n")

    extras = [json.loads(l) for l in open(args.extra_programs) if l.strip()] if args.extra_programs else []
    programs = collect(args.runs, builder, log, args.libraries, extras)
    save_programs(args.out, programs)
    env = environment(args.core, machine.node)
    where = (env["host"], args.core)
    rows = valid_rows(load_timings(args.out))
    here = [r for r in rows if (r["host"], r["core"]) == where]
    tries = collections.Counter((r["hash"], r["kernel"], r["size"]) for r in here if r["role"] == "job")
    done = {(r["hash"], r["kernel"], r["size"]) for r in here if r["role"] == "job" and final(r)}
    answers = {(r["hash"], r["kernel"]) for r in programs if r["run"] != "baseline" and r["hash"]}
    jobs = [(h, k, s) for h, k in sorted(answers) for s in SIZES if (h, k, s) not in done]
    log(f"{len(answers)} distinct answer programs, {len(jobs)} of {2 * len(answers)} measurements to do, "
        f"estimate {estimate(jobs) / 3600:.1f} h + baselines")
    if args.estimate:
        return

    session = time.strftime("%Y%m%dT%H%M%S")
    with open(os.path.join(args.out, "timings.jsonl"), "a") as f:
        f.write(json.dumps({"type": "env", "session": session, **env}) + "\n")
    state = {"block": 0, "n": 0}
    block_jobs = []

    def measure(h, kernel, size, role, attempt=1):
        exe, err = builder.exe(kernel, h)
        row = machine.run(exe, size) if exe else {"status": "link_fail", "detail": [err], "contended": False}
        row = {"type": "timing", "session": session, "block": state["block"], "time": time.time(), "host": env["host"],
               "core": args.core, "harness": harness_id(kernel), "hash": h, "kernel": kernel, "size": size, "role": role,
               "try": attempt, **row}
        with open(os.path.join(args.out, "timings.jsonl"), "a") as f:
            f.write(json.dumps(row) + "\n")
        return row

    def measure_final(h, kernel, size, role, attempt=1):
        while True:
            row = measure(h, kernel, size, role, attempt)
            if final(row):
                return row
            attempt += 1
            time.sleep(10)

    baselines = [r for r in programs if r["run"] == "baseline" and r["hash"]]
    reference = {}
    warm_up(builder, machine, log)
    log(f"session {session}: {len(baselines) * 2} baseline measurements")
    for r in baselines:
        for s in SIZES:
            row = measure_final(r["hash"], r["kernel"], s, "baseline")
            if r["variant"] == REFERENCE:
                reference[r["kernel"], s] = row
            if row["status"] != "ok":
                log(f"baseline {r['cell']} {s}: {row['status']}")

    earlier = sorted({(r["hash"], r["kernel"], r["size"]) for r in here
                      if r["role"] == "job" and r["status"] == "ok" and final(r)})
    rng = random.Random(args.seed)
    if earlier:
        old = {(r["hash"], r["kernel"], r["size"]): r for r in here if r["role"] == "job" and r["status"] == "ok"}
        devs = []
        for key in rng.sample(earlier, min(RECHECKS, len(earlier))):
            row = measure_final(*key, "recheck")
            if row["status"] == "ok":
                devs.append(row["med_ns"] / old[key]["med_ns"] - 1)
        worst = max(abs(d) for d in devs) if devs else 0
        log(f"recheck of {len(devs)} earlier measurements: median |dev| {100 * statistics.median(map(abs, devs)):.2f}%, "
            f"max {100 * worst:.2f}%" + ("  WARNING: above 2%, earlier timings may not be comparable" if
                                         statistics.median(map(abs, devs)) > DRIFT else ""))

    rng.shuffle(jobs)
    queue = collections.deque((j, tries[j] + 1) for j in jobs)
    canaries = [(k, s) for k in kernels() for s in SIZES if (k, s) in reference and reference[k, s]["status"] == "ok"]
    rng.shuffle(canaries)
    start, total = time.time(), len(queue)
    finished = 0
    while queue:
        (h, kernel, size), attempt = queue.popleft()
        row = measure(h, kernel, size, "job", attempt)
        if final(row):
            finished += 1
            block_jobs.append((h, kernel, size))
        else:
            queue.append(((h, kernel, size), attempt + 1))
        state["n"] += 1
        eta = (time.time() - start) / max(finished, 1) * (total - finished)
        log(f"[{finished}/{total}] {kernel} {size} {h[:8]} {row['status']}"
            + (f" {row['med_ns'] / 1e6:.3f} ms" if row.get("med_ns") else "")
            + (" contended" if row["contended"] else "") + f"  eta {eta / 3600:.1f} h")
        if state["n"] % CANARY_EVERY == 0 and canaries:
            k, s = canaries[(state["n"] // CANARY_EVERY) % len(canaries)]
            ref = reference[k, s]["med_ns"]
            dev = [measure_final(reference[k, s]["hash"], k, s, "canary")["med_ns"] / ref - 1]
            if abs(dev[0]) > DRIFT:
                dev.append(measure_final(reference[k, s]["hash"], k, s, "canary")["med_ns"] / ref - 1)
            if all(abs(d) > DRIFT for d in dev):
                log(f"canary {k} {s} drifted {100 * dev[-1]:+.1f}%: re-measuring {len(block_jobs)} jobs")
                with open(os.path.join(args.out, "timings.jsonl"), "a") as f:
                    f.write(json.dumps({"type": "invalidate", "session": session, "block": state["block"]}) + "\n")
                queue.extend((j, 1) for j in block_jobs)
                finished -= len(block_jobs)
            state["block"] += 1
            block_jobs = []
    for k, s in sorted(reference):
        measure_final(reference[k, s]["hash"], k, s, "baseline_end")
    log("done")


if __name__ == "__main__":
    main()
