# shared helpers for the failure classification in results/error_analysis

import json
import os

from desc_repair import CATEGORY, trajectories
from gen_desc import DESC, ROOT, load_records
from paths import code_file, run_dir as frozen

# label sets: the runs and models each label file covers (as failure_counts.SETS)
SET = os.environ.get("EA_SET", "main")
RUNS = {run: frozen(run) for run in ({"claude": ["desc_claude"]}.get(SET, ["desc_full", "desc_plan", "desc_refplan"]))}
MODELS = {"main": {"Qwen/Qwen3.8-27B@reasoning-none", "deepseek-ai/DeepSeek-V4-Flash", "moonshotai/Kimi-K3",
                   "zai-org/GLM-5.3-Flash"},
          "new": {"nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B", "XiaomiMiMo/MiMo-V2.6-Pro-RL", "moonshotai/Kimi-K3.1-Pro"}
          }.get(SET)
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
                       "asm": asm_file(run, tag, r.get("asm_sha"))}


def asm_file(run, tag, asm_sha=None):
    # program of attempt <cell>.r<round> in answers/<run>/
    cell, rnd = tag.rsplit(".r", 1)
    return code_file(run, cell, rnd, asm_sha) or code_file(run, cell, rnd) or ""


def retest_path(a):
    return os.path.join(OUT, "retest", a["run"], a["tag"] + ".json")


def load_retest(a):
    path = retest_path(a)
    return json.load(open(path)) if os.path.exists(path) else {}


def kernel_dir(kernel, sweep=None):
    return os.path.join(BASE, "drivers", f"{kernel}_{sweep}") if sweep else os.path.join(DESC, kernel)
