import collections
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from desc_perf import Data, cells_of, geomean, bootstrap, kernel_geomean  # noqa: E402
from perf_run import SIZES  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOME = os.path.expanduser("~")
MAIN = os.path.join(REPO, "results", "perf")
LIB = os.path.join(REPO, "results", "perf_lib")
UNTIMED = os.path.join(REPO, "results", "rebuild", "timing", "untimed", "perf")
FREEZE = os.path.join(os.environ.get("FREEZE_DIR", os.path.join(REPO, "freeze")), "results")
PAPER = os.environ.get("PAPER_SECTIONS", "paper/sections")  # the paper's sections/ folder
TEXTBOOK_RUNS = ["desc_claude", "desc_full", "desc_thinking"]

CL, FU, TH = "desc_claude", "desc_full", "desc_thinking"
SPEED_VARIANTS = [
    ("Claude Opus 5", CL, "claude-opus-5@thinking-on"),
    ("Claude Opus 5 (no thinking)", CL, "claude-opus-5@thinking-off"),
    ("Claude Opus 5.5", CL, "claude-opus-5-5@thinking-on"),
    ("MiMo-V2.6-Pro-RL", FU, "XiaomiMiMo/MiMo-V2.6-Pro-RL"),
    ("GLM-5.3-Flash (``no reasoning'')", TH, "zai-org/GLM-5.3-Flash@reasoning-none"),
    ("Kimi-K3", FU, "moonshotai/Kimi-K3"),
    ("Kimi-K3.1-Pro", FU, "moonshotai/Kimi-K3.1-Pro"),
    ("GLM-5.3-Flash", FU, "zai-org/GLM-5.3-Flash"),
    ("Nemotron-3-Ultra", FU, "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B"),
    ("Claude Sonnet 5.5", CL, "claude-sonnet-5-5@thinking-on"),
    ("Claude Haiku 5.5", CL, "claude-haiku-5-5@thinking-on"),
    ("Claude Sonnet 5 (no thinking)", CL, "claude-sonnet-5@thinking-off"),
    ("Claude Sonnet 5", CL, "claude-sonnet-5@thinking-on"),
    ("Nemotron-3-Ultra (no reasoning)", TH, "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none"),
    ("MiMo-V2.6-Pro-RL (no reasoning)", TH, "XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none"),
    ("DeepSeek-V4-Flash (reasoning)", TH, "deepseek-ai/DeepSeek-V4-Flash@reasoning-medium"),
    ("Qwen3.8-27B (reasoning)", TH, "Qwen/Qwen3.8-27B@reasoning-low"),
    ("DeepSeek-V4-Flash", FU, "deepseek-ai/DeepSeek-V4-Flash"),
    ("Claude Haiku 4.5 (no thinking)", CL, "claude-haiku-4-5-20251001@thinking-off"),
    ("Qwen3.8-27B", FU, "Qwen/Qwen3.8-27B@reasoning-none"),
    ("Claude Haiku 4.5", CL, "claude-haiku-4-5-20251001@thinking-on"),
]
FIVE = [("Claude Opus 5", CL, "claude-opus-5@thinking-on"), ("Claude Opus 5.5", CL, "claude-opus-5-5@thinking-on"),
        ("Kimi-K3", FU, "moonshotai/Kimi-K3"), ("MiMo-V2.6-Pro-RL", FU, "XiaomiMiMo/MiMo-V2.6-Pro-RL"),
        ("Kimi-K3.1-Pro", FU, "moonshotai/Kimi-K3.1-Pro")]
SONNET = ("Claude Sonnet 5.5", CL, "claude-sonnet-5-5@thinking-on")
BLAS = {"BLAS-1": ["axpy", "dot", "nrm2", "scal"], "BLAS-2": ["atax", "bicg", "gemver", "gesummv", "mvt", "trmv"],
        "BLAS-3": ["2mm", "3mm", "gemm", "syrk", "trmm"]}


class Merged:
    """main timings, plus the 9 passing programs the main timings never collected, timed in their own session
    (speed over that session's gcc -O2)"""

    def __init__(self):
        self.main = Data(MAIN, "med")
        self.extra = Data(UNTIMED, "med")
        self.programs = self.main.programs + [p for p in self.extra.programs if p["run"] != "baseline"]
        self.base, self.ref, self.base_hash = self.main.base, self.main.ref, self.main.base_hash
        self.extra_hashes = {h for (h, k, s) in self.extra.job}

    def _d(self, h):
        return self.extra if h in self.extra_hashes else self.main

    def speedup(self, h, k, s):
        return self._d(h).speedup(h, k, s)

    def status(self, h, k, s):
        return self._d(h).status(h, k, s)

    def counts(self, h, k, s):
        return self._d(h).counts(h, k, s)


def load(merged=True, runs=TEXTBOOK_RUNS):
    data = Merged() if merged else Data(MAIN, "med")
    cells = cells_of([os.path.join(FREEZE, r) for r in runs], data)
    return data, cells


def select(cells, run, model):
    return [c for c in cells if c["run"] == run and c["model"] == model]


def o3(data, k, s):
    return data.ref(k, s) / data.base[k, "gcc-O3-native", s]


def per_kernel(cells, s, over_o3=None):
    out = collections.defaultdict(list)
    for c in cells:
        if c["passed"] and c[s]:
            out[c["kernel"]].append(c[s])
    return {k: geomean(v) for k, v in out.items()}
