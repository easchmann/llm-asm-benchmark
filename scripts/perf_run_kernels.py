#!/usr/bin/env python3
# perf_run.py with --kernels applied to the answer programs as well (perf_run.collect filters only the baselines)
# usage: python3 scripts/perf_run_kernels.py RUN_DIR... --kernels K... --out DIR [--core 20]
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import perf_run  # noqa: E402

_collect = perf_run.collect


def collect(*args, **kwargs):
    keep = set(perf_run.kernels())
    return [r for r in _collect(*args, **kwargs) if r["kernel"] in keep]


perf_run.collect = collect

if __name__ == "__main__":
    perf_run.main()
