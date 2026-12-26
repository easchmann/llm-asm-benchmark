# Locations in the repository. Every script reads its inputs and writes its outputs through these names.
#   harness/    kernels (spec, description levels, drivers, references, faulty variants), common headers, the timing
#               and counter headers, and the Fortran baselines of the application kernels
#   prompts/, plans/   prompt templates and the teacher plans
#   data/       what was collected and measured: run records, programs, check results, timings, labels, instruction
#               counts; written only by the run, check and timing steps
#   results/    what the analysis scripts compute from data/ (reproduce.sh numbers); can be deleted and rebuilt
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import csv
import os

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HARNESS = os.path.join(REPO, "harness")
KERNELS = os.path.join(HARNESS, "kernels")        # one folder per kernel
COMMON = os.path.join(HARNESS, "common")          # check.h, shims and headers of the correctness tests
TIMING_H = os.path.join(COMMON, "timing")         # bench.h and the check.h the timings were made with
COUNTERS_H = os.path.join(HARNESS, "counters")    # bench.h of the hardware-counter sessions
HYDRO = os.path.join(HARNESS, "hydro")            # Fortran baselines of the application kernels
PROMPTS = os.path.join(REPO, "prompts")
PLANS = os.path.join(REPO, "plans")

DATA = os.path.join(REPO, "data")
FREEZE = os.path.join(DATA, "freeze", "results")  # frozen run records: <run>/calls/*.jsonl
ANSWERS = os.path.join(DATA, "answers")           # programs: <run>/<file>, <run>/manifest.csv
NEW_RUNS = os.path.join(DATA, "runs")             # records of runs started with scripts/generate/run_desc.py
TIMING = os.path.join(DATA, "timing")
TIMING_SETS = {"textbook": os.path.join(TIMING, "textbook"), "application": os.path.join(TIMING, "application"),
               "library": os.path.join(TIMING, "library")}
SESSIONS = os.path.join(TIMING, "sessions")       # side timing sessions (repeat, xform, counters, untimed, ...)
CHECKS = os.path.join(DATA, "checks")             # held-out, poison, benchmark sizes, preprocessor, faulty variants
LABELS = os.path.join(DATA, "labels")             # failure labels: rules, judge verdicts, hand labels, drivers
SIMD_COUNTS = os.path.join(DATA, "simd_counts")   # executed instruction counts of the SIMD label

RESULTS = os.path.join(REPO, "results")
RUNS = ["desc_full", "desc_claude", "desc_viac", "desc_thinking", "desc_spark", "desc_lib", "desc_plan", "desc_refplan",
        "desc_resample", "desc_renamed"]


def run_dir(run):
    return os.path.join(FREEZE, run)


_manifest = {}


def _load(run):
    if run not in _manifest:
        rows = {}
        with open(os.path.join(ANSWERS, run, "manifest.csv"), newline="") as f:
            for r in csv.DictReader(f):
                if r["status"] != "missing":
                    rows[(r["cell"], int(r["round"]), r["asm_sha"])] = r["file"]
                    rows.setdefault((r["cell"], int(r["round"]), None), r["file"])
        _manifest[run] = rows
    return _manifest[run]


def code_file(run, cell, rnd, asm_sha=None):
    """Path of the program of (cell, round) in data/answers/<run>/, or None. With asm_sha, the file with that hash
    (a cell and round answered twice has two files); without it, the first file listed for the cell and round."""
    name = _load(run).get((cell, int(rnd), asm_sha))
    return os.path.join(ANSWERS, run, name) if name else None


def final_file(run, cell):
    """Path of the program of the final attempt of a cell (manifest column final = 1), or None."""
    if (run, "final") not in _manifest:
        with open(os.path.join(ANSWERS, run, "manifest.csv"), newline="") as f:
            _manifest[run, "final"] = {r["cell"]: r["file"] for r in csv.DictReader(f)
                                       if r["final"] == "1" and r["status"] != "missing"}
    name = _manifest[run, "final"].get(cell)
    return os.path.join(ANSWERS, run, name) if name else None


def program_file(p):
    """Path of a timed program, given its row in a timing folder's programs.jsonl (run, cell, round): the final
    attempt's file when it has that round, else the file of that cell and round."""
    f = final_file(p["run"], p["cell"])
    if f and os.path.basename(f).startswith(f"{p['cell']}.r{p['round']}."):
        return f
    return code_file(p["run"], p["cell"], p["round"])
