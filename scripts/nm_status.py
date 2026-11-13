#!/usr/bin/env python3
# status of the new-models runs (Nemotron, MiMo, Kimi-K3.1-Pro): per run and variant the finished cells, no-answer and interrupted cells,
# first-try / after-repair pass counts and gateway time-outs; markdown table for NEW_MODELS.md
# usage: python3 scripts/nm_status.py
import collections
import os
import sys

from desc_repair import classify, trajectories
from gen_desc import load_records
from md import table

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NEW = ("nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B", "XiaomiMiMo/MiMo-V2.6-Pro-RL", "moonshotai/Kimi-K3.1-Pro")
# Kimi-K3.1-Pro ignores every reasoning off-switch (as Kimi-K3), so it has no desc_thinking cells
SKIP = {("desc_thinking", "moonshotai/Kimi-K3.1-Pro")}
# run: (cells expected per variant, variant suffixes); desc_thinking: none = the switched variant, "" = control slice
RUNS = {"desc_full": (480, [""]), "desc_viac": (480, [""]), "desc_spark": (180, [""]), "desc_lib": (80, [""]),
        "desc_thinking": ({"": 96, "@reasoning-none": 480}, ["@reasoning-none", ""]),
        "desc_plan": (480, [""]), "desc_refplan": (480, [""])}


def main():
    rows = []
    for run, (expected, variants) in RUNS.items():
        recs = [r for r in load_records(os.path.join(ROOT, "results", run)) if r["model"].split("@")[0] in NEW]
        cells = trajectories(recs)
        for model in NEW:
            if (run, model) in SKIP:
                continue
            for v in variants:
                label = model + v
                mine = {c: rs for c, rs in cells.items() if rs[0]["model"] == label}
                kinds = collections.Counter(classify(rs) for rs in mine.values())
                answered = [rs for rs in mine.values() if rs[0]["stage"] != "no_answer"]
                timeouts = sum("504" in (r.get("error") or "") or "imed out" in (r.get("error") or "")
                               for r in recs if r["model"] == label)
                exp = expected[v] if isinstance(expected, dict) else expected
                done = len(answered)
                rows.append([run, label.split("/")[1], f"{done}/{exp}", kinds["no answer"], kinds["interrupted"],
                             sum(rs[0]["stage"] == "pass" for rs in answered), sum(rs[-1]["stage"] == "pass" for rs in answered),
                             timeouts, max((r.get("time") or "" for r in recs if r["model"] == label), default="")[5:16]])
    table(["run", "variant", "answered / expected", "no answer (resumable)", "interrupted", "pass first try",
           "pass after repair", "gateway time-out records", "last record"], rows)


if __name__ == "__main__":
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    main()
