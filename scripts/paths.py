# Locations of the data in the repository. Every script reads its inputs through these names.
#   freeze/results/<run>/calls/*.jsonl   run records (one line per model answer and test)
#   answers/<run>/<file>                 generated programs; answers/<run>/manifest.csv maps cell, round, asm_sha -> file
#   results/                             timing data, rechecks, labels, and the outputs of the analysis scripts
import csv
import os

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DESC = os.path.join(REPO, "kernels", "desc")
FREEZE = os.path.join(os.environ.get("FREEZE_DIR", os.path.join(REPO, "freeze")), "results")
ANSWERS = os.path.join(REPO, "answers")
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
    """Path of the program of (cell, round) in answers/<run>/, or None. With asm_sha, the file with that hash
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
