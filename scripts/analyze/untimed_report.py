#!/usr/bin/env python3
# Report of the session that times the passing answers the main timings never collected (untimed_answers.py):
# the nine programs at both sizes (status of the result check, time, speed over gcc -O2 and gcc -O3 of the session), and
# the number of timed passing programs of the main timings with and without them.
# usage: python3 scripts/analyze/untimed_report.py UNTIMED_DIR > UNTIMED_DIR/report.md
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import collections
import json
import os
import sys

from desc_perf import Data  # noqa: E402
from perf_run import SIZES  # noqa: E402

from paths import TIMING_SETS  # noqa: E402
# desc_thinking cells that repeat a variant of desc_full (default reasoning of MiMo, DeepSeek, Nemotron, GLM; Qwen
# without reasoning) are not extra variants of the 21 textbook variants
DUPLICATES = {"XiaomiMiMo/MiMo-V2.6-Pro-RL", "deepseek-ai/DeepSeek-V4-Flash", "nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B",
              "zai-org/GLM-5.3-Flash", "Qwen/Qwen3.8-27B@reasoning-none"}


def main():
    d = sys.argv[1]
    new = Data(os.path.join(d, "perf"), "med")
    envs = new.envs
    print("# Passing programs the main timings never collected\n")
    for e in envs:
        print(f"Session {e['session'] if 'session' in e else ''}: {e['host']} core {e['core']}, kernel {e['kernel']}, {e['gcc']}, "
              f"{e['clang']}, microcode {e['microcode']}, boost {e['boost']}, governor {e['governor']}\n")
    print("| run | cell | kernel | small | large | small ms | large ms | speed over gcc -O2 small / large | over gcc -O3 small / large |")
    print("|---|---|---|---|---|---|---|---|---|")
    progs = [p for p in new.programs if p["run"] != "baseline"]
    ok = 0
    for p in sorted(progs, key=lambda p: (p["run"], p["cell"])):
        h, k = p["hash"], p["kernel"]
        st = [new.status(h, k, s) for s in SIZES]
        ms = [new.job[h, k, s]["med_ns"] / 1e6 if (h, k, s) in new.job and st[i] == "ok" else None for i, s in enumerate(SIZES)]
        sp = [new.speedup(h, k, s) for s in SIZES]
        o3 = [new.base[k, "gcc-O3-native", s] and new.ref(k, s) / new.base[k, "gcc-O3-native", s] for s in SIZES]
        ok += all(x == "ok" for x in st)
        f = lambda x, fmt: "-" if x is None else format(x, fmt)
        print(f"| {p['run']} | {p['cell']}.r{p['round']} | {k} | {st[0]} | {st[1]} | {f(ms[0], '.4g')} | {f(ms[1], '.4g')} | "
              f"{f(sp[0], '.2f')} / {f(sp[1], '.2f')} | "
              f"{f(sp[0] / o3[0] if sp[0] and o3[0] else None, '.2f')} / {f(sp[1] / o3[1] if sp[1] and o3[1] else None, '.2f')} |")
    print(f"\n{len(progs)} programs, {ok} timed ok at both sizes.\n")

    print("## Timed passing programs\n")
    tb = [p for p in map(json.loads, open(os.path.join(TIMING_SETS["textbook"], "programs.jsonl")))
          if p["run"] in ("desc_claude", "desc_full", "desc_thinking") and p.get("hash")]
    textbook = [p for p in tb if not (p["run"] == "desc_thinking" and p["model"] in DUPLICATES)]
    app = [p for p in map(json.loads, open(os.path.join(TIMING_SETS["application"], "programs.jsonl")))
           if p["run"] == "desc_spark" and p.get("hash")]
    n_new = collections.Counter("textbook" if p["run"] == "desc_thinking" else "application" for p in progs)
    print("| set | main timings | with the programs of this session |\n|---|---|---|")
    print(f"| textbook (assembly cells of desc_claude, desc_full, desc_thinking without the desc_thinking cells that repeat a "
          f"desc_full variant) | {len(textbook)} | {len(textbook) + n_new['textbook']} |")
    print(f"| application (desc_spark cells with a program) | {len(app)} | {len(app) + n_new['application']} |")
    print(f"\nAll passing asm cells of the three textbook runs, duplicates included: {len(tb)}.")


if __name__ == "__main__":
    main()
