# shared helpers for the failure classification in results/error_analysis

import json
import os

from desc_repair import CATEGORY, trajectories
from gen_desc import DESC, ROOT, load_records

HOME = os.path.expanduser("~")
SET = os.environ.get("EA_SET", "main")
RUNS = {
    "main": {
        "desc_full": os.path.join(HOME, "llm-asm-benchmark", "results", "desc_full"),
        "desc_plan": os.path.join(ROOT, "results", "desc_plan"),
        "desc_refplan": os.path.join(ROOT, "results", "desc_refplan"),
    },
    "claude": {"desc_claude": os.path.join(HOME, "llm-asm-claude", "results", "desc_claude")},
    "new": {run: os.path.join(HOME, "llm-asm-newmodels", "results", run) for run in ("desc_full", "desc_plan", "desc_refplan")},
}[SET]
MODELS = {"new": {"nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B", "XiaomiMiMo/MiMo-V2.6-Pro-RL", "moonshotai/Kimi-K3.1-Pro"}}.get(SET)
BASE = os.path.join(ROOT, "results", "error_analysis")
OUT = BASE if SET == "main" else os.path.join(BASE, SET)
CATEGORIES = ["A", "B", "C", "D", "E", "F", "G", "X"]


def cells(run_dir):
    return {c: rs for c, rs in trajectories(load_records(run_dir)).items() if MODELS is None or rs[0]["model"] in MODELS}


def attempts(runs=RUNS):
    for run, run_dir in runs.items():
        for cell, rounds in sorted(cells(run_dir).items()):
            for r in rounds:
                if r["stage"] in ("pass", "no_answer"):
                    continue
                tag = f"{cell}.r{r['round']}"
                yield {"run": run, "run_dir": run_dir, "cell": cell, "tag": tag, "model": r["model"],
                       "kernel": r["kernel"], "kernel_category": CATEGORY[r["kernel"]], "level": r["level"],
                       "repeat": r["repeat"], "attempt": r["round"], "stage": r["stage"], "rec": r,
                       "asm": os.path.join(run_dir, "code", tag + ".S")}


def retest_path(a):
    return os.path.join(OUT, "retest", a["run"], a["tag"] + ".json")


def load_retest(a):
    path = retest_path(a)
    return json.load(open(path)) if os.path.exists(path) else {}


def kernel_dir(kernel, sweep=None):
    return os.path.join(BASE, "drivers", f"{kernel}_{sweep}") if sweep else os.path.join(DESC, kernel)
