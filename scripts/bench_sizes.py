#!/usr/bin/env python3
"""Correctness of every final passing answer at the two benchmark sizes (small, large), without timing.

For each final passing answer (final attempt by the time field, see desc_repair.trajectories) the status at each size
comes from the timing data on main when that data has the program, and from a correctness-only run
(`bench small|large check`, which compares against the reference and prints one JSON line without measuring) when it
does not.

Rules
- Program identity: the object code of the answer, built as perf_run.Builder.answer does (gcc -c, plus C_FLAGS for C
  answers; objcopy --strip-all and the same -R sections), hashed with SHA-256, first 16 hex digits. The timing data is
  keyed by this hash and the kernel. The answer files are the ones recovered by scripts/answer_code.py.
- Timing rows count if they are of type "timing", role "job", not dropped by an "invalidate" row (same session and
  block) and made with the harness that was current when the timing was done. That harness is the one of the commit
  before the held-out change (HARNESS_REV): bench.c, ref.c, common/bench.h and common/check.h of that commit hash to the
  harness ids in the rows (checked for every kernel, otherwise the script stops). The first timing session of the
  textbook set used an older harness; its rows are not used.
- A row is final if it is not contended or has try >= MAX_TRIES (perf_run.final). If a program has several final rows
  for a size, the latest by time is used. status: ok, crash, timeout, wrong_large (wrong result at that size),
  link_fail, error.
- Timing data lookup: textbook kernels in results/perf, hydro kernels in results/desc_spark/perf, library kernels in
  results/perf_lib; programs.jsonl of the same directory is used as a cross-check (run, cell, round -> hash).
- Programs without a final timing row at a size are run in check mode here: executable = bench.c + ref.c (compiled -O2
  -I common, from the HARNESS_REV files) + the answer object, run under the harness limits (120 s wall, 300 s CPU, 4000
  MB address space). The row is marked source "check". No time is taken from these runs.
- A program with status timeout at a size (the timing process kills a run after 120 s wall / 300 s CPU, and the
  check above has the same limits) is run again in check mode at that size without those limits (--long-seconds wall and
  CPU, default 3600). If it then computes the correct result its status becomes ok_slow (counts as correct at the
  benchmark size, the way the paper counts the programs that exceed the timing limit but compute the right result); any
  other outcome is kept (wrong_large, crash) and a run that exceeds even --long-seconds stays timeout, which does not
  count as correct. Results are cached in long_checks.jsonl.
- Identical programs (same kernel and object hash) are checked once; check results are cached in checks.jsonl so that
  an interrupted run resumes.
- A cell counts as correct at the benchmark sizes if status is ok at both sizes.

usage: python3 scripts/bench_sizes.py --freeze DIR --codes DIR --out DIR [--jobs 8] [--long-seconds 3600]
          [--skip-long KERNEL...] [--sizes-file NAME]   (--skip-long leaves those kernels' timeouts as timeout and
          writes NAME, for a provisional result while the slow runs of those kernels are still going)
"""

import argparse
import collections
import concurrent.futures
import hashlib
import json
import os
import resource
import shutil
import subprocess
import tempfile
import time

import perf_run as P
from desc_repair import trajectories
from gen_desc import C_FLAGS, ROOT, load_records
from heldout_recheck import kernel_set

HARNESS_REV = "802cea0^"
RUNS = ["desc_full", "desc_claude", "desc_thinking", "desc_viac", "desc_plan", "desc_refplan", "desc_spark", "desc_lib"]
TIMING_DIR = {"textbook": "results/perf", "spark": "results/desc_spark/perf", "library": "results/perf_lib"}


def harness_source(dest):
    """kernels/desc as of HARNESS_REV"""
    shutil.rmtree(dest, ignore_errors=True)
    os.makedirs(dest)
    tar = subprocess.run(["git", "-C", ROOT, "archive", HARNESS_REV, "kernels/desc"], capture_output=True, check=True)
    subprocess.run(["tar", "-x", "-C", dest], input=tar.stdout, check=True)
    return os.path.join(dest, "kernels", "desc")


def harness_ids(desc):
    h = {}
    for k in sorted(d for d in os.listdir(desc) if os.path.exists(os.path.join(desc, d, "bench.c"))):
        x = hashlib.sha256()
        for path in (os.path.join(desc, k, "bench.c"), os.path.join(desc, k, "ref.c"),
                     os.path.join(desc, "common", "bench.h"), os.path.join(desc, "common", "check.h")):
            x.update(open(path, "rb").read())
        h[k] = x.hexdigest()[:12]
    return h


def object_hash(path):
    with tempfile.TemporaryDirectory(prefix="bsz_") as tmp:
        obj, stripped = os.path.join(tmp, "x.o"), os.path.join(tmp, "s.o")
        c = path.endswith(".c")
        r = subprocess.run(["gcc", *(C_FLAGS if c else []), "-c", path, "-o", obj], capture_output=True, text=True)
        if r.returncode:
            return None, r.stderr[-300:]
        subprocess.run(["objcopy", *P.STRIP, obj, stripped], check=True)
        return hashlib.sha256(open(stripped, "rb").read()).hexdigest()[:16], None


def timing_status(rootdir, ids):
    """(hash, kernel, size) -> final status row, from a timing directory"""
    rows = P.load_timings(os.path.join(rootdir))
    dropped = {(r["session"], r["block"]) for r in rows if r.get("type") == "invalidate"}
    out = {}
    for r in rows:
        if (r.get("type") == "timing" and r["role"] == "job" and (r["session"], r["block"]) not in dropped
                and r["harness"] == ids.get(r["kernel"]) and P.final(r)):
            k = (r["hash"], r["kernel"], r["size"])
            if k not in out or r["time"] >= out[k]["time"]:
                out[k] = r
    return out


def limits():
    resource.setrlimit(resource.RLIMIT_CPU, (P.CPU_SECONDS, P.CPU_SECONDS))
    resource.setrlimit(resource.RLIMIT_AS, (P.MEM_MB << 20, P.MEM_MB << 20))
    resource.setrlimit(resource.RLIMIT_FSIZE, (1 << 20, 1 << 20))


class Checker:
    """bench small|large check, built from the HARNESS_REV sources"""

    def __init__(self, desc, work):
        self.desc, self.work = desc, work
        self.objs = {}

    def harness(self, kernel):
        if kernel not in self.objs:
            d = os.path.join(self.work, "harness", kernel)
            os.makedirs(d, exist_ok=True)
            objs = []
            for src in ("bench.c", "ref.c"):
                obj = os.path.join(d, src[:-2] + ".o")
                subprocess.run(["gcc", "-O2", "-I", os.path.join(self.desc, "common"), "-c",
                                os.path.join(self.desc, kernel, src), "-o", obj], check=True)
                objs.append(obj)
            self.objs[kernel] = objs
        return self.objs[kernel]

    def run_long(self, kernel, path, size, seconds):
        with tempfile.TemporaryDirectory(prefix="bsz_", dir=self.work) as tmp:
            obj, exe = os.path.join(tmp, "a.o"), os.path.join(tmp, "a")
            subprocess.run(["gcc", *(C_FLAGS if path.endswith(".c") else []), "-c", path, "-o", obj], check=True)
            subprocess.run(["gcc", *self.harness(kernel), obj, "-o", exe, "-lm"], check=True)

            def lim():
                resource.setrlimit(resource.RLIMIT_CPU, (seconds, seconds))
                resource.setrlimit(resource.RLIMIT_AS, (P.MEM_MB << 20, P.MEM_MB << 20))
                resource.setrlimit(resource.RLIMIT_FSIZE, (1 << 20, 1 << 20))
            t0 = time.time()
            try:
                p = subprocess.run([exe, size, "check"], capture_output=True, text=True, timeout=seconds, preexec_fn=lim)
                rc, out = p.returncode, p.stdout
            except subprocess.TimeoutExpired:
                rc, out = None, ""
            lines = out.strip().splitlines()
            if rc is None or rc == -24:
                row = {"status": "timeout"}
            elif rc < 0:
                row = {"status": "crash", "signal": -rc}
            elif lines and lines[-1].startswith("{"):
                row = json.loads(lines[-1])
            else:
                row = {"status": "error"}
            row["seconds"] = round(time.time() - t0, 1)
            return row

    def run(self, kernel, path):
        with tempfile.TemporaryDirectory(prefix="bsz_", dir=self.work) as tmp:
            obj, exe = os.path.join(tmp, "a.o"), os.path.join(tmp, "a")
            r = subprocess.run(["gcc", *(C_FLAGS if path.endswith(".c") else []), "-c", path, "-o", obj],
                               capture_output=True, text=True)
            if r.returncode:
                return {s: {"status": "build_fail"} for s in P.SIZES}
            r = subprocess.run(["gcc", *self.harness(kernel), obj, "-o", exe, "-lm"], capture_output=True, text=True)
            if r.returncode:
                return {s: {"status": "link_fail"} for s in P.SIZES}
            res = {}
            for size in P.SIZES:
                try:
                    p = subprocess.run([exe, size, "check"], capture_output=True, text=True, timeout=P.TIMEOUT,
                                       preexec_fn=limits)
                    rc, out = p.returncode, p.stdout
                except subprocess.TimeoutExpired:
                    rc, out = None, ""
                lines = out.strip().splitlines()
                if rc is None:
                    row = {"status": "timeout"}
                elif rc < 0:
                    row = {"status": "timeout" if -rc in (24, 9) else "crash", "signal": -rc}
                elif lines and lines[-1].startswith("{"):
                    row = json.loads(lines[-1])
                else:
                    row = {"status": "error"}
                res[size] = row
            return res


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--freeze", required=True)
    p.add_argument("--codes", required=True, help="dir with <run>/code from scripts/answer_code.py")
    p.add_argument("--out", required=True)
    p.add_argument("--jobs", type=int, default=8)
    p.add_argument("--long-seconds", type=int, default=3600)
    p.add_argument("--skip-long", nargs="*", default=[], help="kernels whose timeouts are not rerun (they stay timeout)")
    p.add_argument("--sizes-file", default="sizes.jsonl", help="name of the result file in --out")
    p.add_argument("--work", help="scratch directory (default: OUT/build); use another one for a second run in the same OUT")
    args = p.parse_args()
    os.makedirs(args.out, exist_ok=True)
    work = args.work or os.path.join(args.out, "build")
    desc = harness_source(os.path.join(work, "harness_src"))
    ids = harness_ids(desc)

    timing = {}
    for kset, d in TIMING_DIR.items():
        path = os.path.join(ROOT, d)
        rows = [json.loads(l) for l in open(os.path.join(path, "timings.jsonl")) if l.strip()]
        seen = {r["harness"] for r in rows if r.get("type") == "timing" and r["role"] == "job"}
        timing[kset] = timing_status(path, ids)
        used = {k[1] for k in timing[kset]}
        bad = [k for k in used if k not in ids]
        assert not bad, bad
        print(f"{kset}: {len(timing[kset])} final (program, kernel, size) rows, harness ids in file {len(seen)}")
    programs = {}
    for kset, d in TIMING_DIR.items():
        for l in open(os.path.join(ROOT, d, "programs.jsonl")):
            r = json.loads(l)
            if r["run"] != "baseline":
                programs[kset, r["run"], r["cell"], r["round"]] = r["hash"]

    answers = []
    for run in RUNS:
        for cell, rounds in sorted(trajectories(load_records(os.path.join(args.freeze, "results", run))).items()):
            r = rounds[-1]
            if r["stage"] == "pass":
                base = os.path.join(args.codes, run, "code", f"{r['cell']}.r{r['round']}")
                path = next((base + e for e in (".S", ".c") if os.path.exists(base + e)), None)
                answers.append({"run": run, "cell": cell, "model": r["model"], "kernel": r["kernel"],
                                "round": r["round"], "kernel_set": kernel_set(r["kernel"]), "path": path})
    assert all(a["path"] for a in answers), "answer code missing"

    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
        hashed = list(pool.map(lambda a: object_hash(a["path"]), answers))
    for a, (h, err) in zip(answers, hashed):
        a["hash"], a["build_error"] = h, err

    todo = []
    for a in answers:
        t = timing[a["kernel_set"]]
        a["from_programs"] = programs.get((a["kernel_set"], a["run"], a["cell"], a["round"]))
        a["sizes"] = {}
        for s in P.SIZES:
            row = t.get((a["hash"], a["kernel"], s)) or (t.get((a["from_programs"], a["kernel"], s))
                                                         if a["from_programs"] else None)
            if row:
                a["sizes"][s] = {"status": row["status"], "source": "timing"}
        if len(a["sizes"]) < len(P.SIZES):
            todo.append(a)
    print(f"{len(answers)} final passing answers, {len(todo)} without a timing row at both sizes: running checks")

    checker = Checker(desc, work)
    cache_path = os.path.join(args.out, "checks.jsonl")
    cache = {}
    if os.path.exists(cache_path):
        for l in open(cache_path):
            r = json.loads(l)
            cache[r["key"]] = r["res"]
    groups = collections.defaultdict(list)
    for a in todo:
        groups[f"{a['kernel']} {a['hash']}"].append(a)
    pending = [(k, v[0]) for k, v in sorted(groups.items()) if k not in cache]
    print(f"{len(groups)} distinct programs to check, {len(pending)} not in the cache", flush=True)
    for _, a in pending:   # build each kernel's harness once, serially
        checker.harness(a["kernel"])
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool, open(cache_path, "a") as f:
        for (k, a), res in zip(pending, pool.map(lambda t: checker.run(t[1]["kernel"], t[1]["path"]), pending)):
            cache[k] = res
            f.write(json.dumps({"key": k, "res": res}) + "\n")
            f.flush()
    for a in todo:
        res = cache[f"{a['kernel']} {a['hash']}"]
        for s in P.SIZES:
            if s not in a["sizes"]:
                a["sizes"][s] = {"status": res[s]["status"], "source": "check"}

    slow = {}
    for a in answers:
        for s in P.SIZES:
            if a["sizes"][s]["status"] == "timeout" and a["kernel"] not in args.skip_long:
                slow.setdefault((a["kernel"], a["hash"], s), a["path"])
    long_path = os.path.join(args.out, "long_checks.jsonl")
    long_cache = {}
    if os.path.exists(long_path):
        for l in open(long_path):
            r = json.loads(l)
            long_cache[r["key"]] = r["res"]
    # the quick ones first (the O(n^2) fft programs of the library set take about 0.5-2 h each at the large size)
    pend = [(k, v) for k, v in sorted(slow.items(), key=lambda kv: (kv[0][0] == "fft", kv[0])) if " ".join(k) not in long_cache]
    print(f"{len(slow)} distinct programs with a timeout, {len(pend)} to run without the timing limits", flush=True)
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool, open(long_path, "a") as f:
        for (k, _), res in zip(pend, pool.map(lambda t: checker.run_long(t[0][0], t[1], t[0][2], args.long_seconds), pend)):
            long_cache[" ".join(k)] = res
            f.write(json.dumps({"key": " ".join(k), "res": res}) + "\n")
            f.flush()
    for a in answers:
        for s in P.SIZES:
            if a["sizes"][s]["status"] == "timeout" and a["kernel"] not in args.skip_long:
                res = long_cache[" ".join((a["kernel"], a["hash"], s))]
                a["sizes"][s] = {"status": "ok_slow" if res["status"] == "ok" else res["status"],
                                 "source": a["sizes"][s]["source"] + "+long"}

    with open(os.path.join(args.out, args.sizes_file), "w") as f:
        for a in answers:
            f.write(json.dumps({"run": a["run"], "cell": a["cell"], "model": a["model"], "kernel": a["kernel"],
                                "kernel_set": a["kernel_set"], "round": a["round"], "hash": a["hash"],
                                "programs_hash": a["from_programs"], "build_error": a["build_error"],
                                "small": a["sizes"]["small"]["status"], "large": a["sizes"]["large"]["status"],
                                "small_source": a["sizes"]["small"]["source"],
                                "large_source": a["sizes"]["large"]["source"]}) + "\n")
    c = collections.Counter((a["kernel_set"], a["sizes"]["small"]["status"], a["sizes"]["large"]["status"],
                             a["sizes"]["small"]["source"]) for a in answers)
    for k, v in sorted(c.items()):
        print(*k, v)
    shutil.rmtree(os.path.join(work, "harness"), ignore_errors=True)


if __name__ == "__main__":
    main()
