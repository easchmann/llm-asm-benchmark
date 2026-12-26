#!/usr/bin/env python3
# final attempt of a cell (trajectories), trajectory class of its rounds (classify), kernel categories (CATEGORY)

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import collections
import datetime


ORDER = ["extract_fail", "forbidden", "incomplete", "compile_fail", "assemble_fail", "link_fail", "crash", "timeout",
         "wrong", "pass"]
RANK = {s: i for i, s in enumerate(ORDER)}
CATEGORY = {
    "axpy": "blas1", "dot": "blas1", "scal": "blas1", "nrm2": "blas1",
    "atax": "blas2", "bicg": "blas2", "mvt": "blas2", "gemver": "blas2", "gesummv": "blas2", "trmv": "blas2",
    "gemm": "blas3", "2mm": "blas3", "3mm": "blas3", "syrk": "blas3", "trmm": "blas3",
    "jacobi1d": "stencil", "jacobi2d": "stencil", "heat3d": "stencil",
    "prefix_sum": "integer", "histogram": "integer", "popcount": "integer",
    "spmv": "irregular", "lower_bound": "irregular", "sort8": "irregular",
    "fft": "library", "cholesky": "library", "lu": "library", "cg": "library",
    # renamed/restructured PolyBench variants (contamination check), same category as the original
    "rn_gemm": "blas3", "rn_trmm": "blas3", "rn_bicg": "blas2", "rn_mvt": "blas2", "rn_gesummv": "blas2",
    "rn_jacobi1d": "stencil",
}


def finished_at(attempt):
    """when an attempt ended: the time of its last record (all timestamps carry the same UTC offset format)"""
    return datetime.datetime.strptime(attempt[-1]["time"], "%Y-%m-%dT%H:%M:%S%z")


def trajectories(records, by_time=True):
    """one list of round records per cell: the final attempt.
    An attempt starts at a round-0 record and is complete if its last record has a stop_reason (an attempt that ended
    without an answer is complete, with stop_reason api_error). Cells with several complete attempts (a retry after a
    gateway time-out or truncation) take the attempt that finished last by its time field; by_time=False takes the
    last one in file order, which picks an earlier failed attempt when the retry sits in an earlier file."""
    attempts = collections.defaultdict(list)
    for r in records:
        if r["round"] == 0:
            attempts[r["cell"]].append([])
        if attempts[r["cell"]]:
            attempts[r["cell"]][-1].append(r)
    cells = {}
    for cell, tries in attempts.items():
        complete = [t for t in tries if t[-1].get("stop_reason")]
        if complete:
            cells[cell] = max(complete, key=finished_at) if by_time else complete[-1]
    return cells


def score(r):
    return RANK[r["stage"]] * 10 + (r.get("sizes_passed") or 0)


def classify(rounds):
    if rounds[0]["stage"] == "no_answer":
        return "no answer"
    if rounds[0]["stage"] == "pass":
        return "first try"
    if rounds[-1]["stage"] == "pass":
        return "fixed"
    answered = [r for r in rounds if r["stage"] != "no_answer"]
    if len(answered) < len(rounds):
        return "interrupted"
    if len(answered) == 1:
        return "not repaired"
    scores = [score(r) for r in answered]
    ups = any(b > a for a, b in zip(scores, scores[1:]))
    downs = any(b < a for a, b in zip(scores, scores[1:]))
    if ups and downs:
        return "oscillating"
    if scores[-1] > scores[0]:
        return "progressing"
    if scores[-1] < scores[0]:
        return "regressing"
    return "stuck"
