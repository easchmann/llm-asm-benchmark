#!/usr/bin/env python3
# dynamic label of the reference kernels built with the benchmark baselines, plus what gcc reports having vectorised
# usage: python3 scripts/time/simd_reference.py --out reference.jsonl [--size large] [--jobs 8]

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import concurrent.futures
import json
import os
import shutil
import subprocess
import sys
import tempfile

from desc_repair import CATEGORY
from gen_desc import KERNELS
from perf_run import BASELINES, function_name
from simd_count import Harness, count


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--size", default="large")
    ap.add_argument("--jobs", type=int, default=8)
    a = ap.parse_args()
    kernels = sorted(k for k, c in CATEGORY.items() if c not in ("hydro", "library") and not k.startswith("rn_"))
    variants = [v for v in BASELINES if shutil.which(BASELINES[v][0])]
    harness = Harness(tempfile.mkdtemp(prefix="simd_harness_"))
    jobs = [(k, v) for k in kernels for v in variants]

    def work(job):
        k, v = job
        w = tempfile.mkdtemp(prefix="simd_")
        try:
            src = os.path.join(KERNELS, k, "ref.c")
            define = (f"-Dref_{k}={function_name(k)}",)
            row = count(harness, k, src, a.size, w, BASELINES[v], define)
            if BASELINES[v][0] == "gcc":
                r = subprocess.run([*BASELINES[v], *define, "-fopt-info-vec-optimized", "-c", src, "-o", os.path.join(w, "y.o")],
                                   capture_output=True, text=True)
                row["gcc_vectorised_loops"] = r.stderr.count("loop vectorized")
        finally:
            shutil.rmtree(w, ignore_errors=True)
        row.update({"kernel": k, "variant": v, "size": a.size})
        return row

    with concurrent.futures.ThreadPoolExecutor(a.jobs) as pool, open(a.out, "w") as f:
        for row in pool.map(work, jobs):
            f.write(json.dumps(row) + "\n")
            f.flush()


if __name__ == "__main__":
    main()
