#!/usr/bin/env python3
# Timing sessions on top of perf_run.py (same machine, core, pinning, busy checks, harness and result rows) for
# measurements the main runner does not do: the same binary timed twice in one session, and a re-timing of a random
# sample of the main timings to see how much the times moved between sessions.
# usage (under the timing lock):
#   flock ~/paper_gaps/locks/zen2.lock python3 scripts/perf_session.py repeat --out DIR [--core 20] [--seed 0]
#       [--repeat-programs 200] [--drift-programs 50]
# Rows go to DIR/timings.jsonl in the format of perf_run.py (role "repeat" with "pass" 1 or 2, role "drift");
# DIR/sample.json lists the sampled programs and their timings in the main runs. DIR/run.log is the log.
import argparse
import collections
import json
import os
import random
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import perf_run  # noqa: E402
from perf_run import (CANARY_EVERY, DRIFT, REFERENCE, SIZES, Builder, Machine, cpu_list, environment, final,  # noqa: E402
                      harness_id)

HOME = os.path.expanduser("~")
MAIN = os.path.join(HOME, "llm-asm-benchmark", "results")
SETS = [("textbook", os.path.join(MAIN, "perf")), ("application", os.path.join(MAIN, "desc_spark", "perf")),
        ("library", os.path.join(MAIN, "perf_lib"))]


class Session:
    def __init__(self, out, core, kernels):
        os.makedirs(out, exist_ok=True)
        self.out = out
        perf_run.ONLY_KERNELS = set(kernels)
        self.core = core
        self.machine = Machine(core)
        os.sched_setaffinity(0, [c for c in os.sched_getaffinity(0)
                                 if c not in cpu_list(f"/sys/devices/system/node/node{self.machine.node}/cpulist")]
                             or os.sched_getaffinity(0))
        self.builder = Builder(out)
        self.env = environment(core, self.machine.node)
        self.id = time.strftime("%Y%m%dT%H%M%S")
        self.timings = os.path.join(out, "timings.jsonl")
        self.block = 0
        self.n = 0
        self.reference = {}
        with open(self.timings, "a") as f:
            f.write(json.dumps({"type": "env", "session": self.id, **self.env}) + "\n")

    def log(self, msg):
        line = time.strftime("%Y-%m-%d %H:%M:%S ") + msg
        print(line, flush=True)
        with open(os.path.join(self.out, "run.log"), "a") as f:
            f.write(line + "\n")

    def measure(self, h, kernel, size, role, attempt=1, **extra):
        exe, err = self.builder.exe(kernel, h)
        row = self.machine.run(exe, size) if exe else {"status": "link_fail", "detail": [err], "contended": False}
        row = {"type": "timing", "session": self.id, "block": self.block, "time": time.time(),
               "host": self.env["host"], "core": self.core, "harness": harness_id(kernel), "hash": h,
               "kernel": kernel, "size": size, "role": role, "try": attempt, **extra, **row}
        with open(self.timings, "a") as f:
            f.write(json.dumps(row) + "\n")
        return row

    def measure_final(self, h, kernel, size, role, **extra):
        attempt = 1
        while True:
            row = self.measure(h, kernel, size, role, attempt, **extra)
            if final(row):
                return row
            attempt += 1
            time.sleep(10)

    def times_reference(self, kernels, role="baseline"):
        for k in sorted(kernels):
            h, err = self.builder.baseline(k, REFERENCE)
            for s in SIZES:
                row = self.measure_final(h, k, s, role)
                if role == "baseline":
                    self.reference[k, s] = row
                if row["status"] != "ok":
                    self.log(f"reference {k} {s}: {row['status']}")

    def run_queue(self, items, role, rng):
        """items: (hash, kernel, size, extra); canary every CANARY_EVERY measurements as in perf_run.py"""
        canaries = [(k, s) for (k, s), r in self.reference.items() if r["status"] == "ok"]
        rng.shuffle(canaries)
        queue = collections.deque((it, 1) for it in items)
        total, finished, block_jobs, start = len(queue), 0, [], time.time()
        while queue:
            (h, kernel, size, extra), attempt = queue.popleft()
            row = self.measure(h, kernel, size, role, attempt, **extra)
            if final(row):
                finished += 1
                block_jobs.append((h, kernel, size, extra))
            else:
                queue.append(((h, kernel, size, extra), attempt + 1))
            self.n += 1
            eta = (time.time() - start) / max(finished, 1) * (total - finished)
            self.log(f"[{role} {finished}/{total}] {kernel} {size} {h[:8]} {row['status']}"
                     + (f" {row['med_ns'] / 1e6:.3f} ms" if row.get("med_ns") else "")
                     + (" contended" if row["contended"] else "") + f"  eta {eta / 60:.0f} min")
            if self.n % CANARY_EVERY == 0 and canaries:
                k, s = canaries[(self.n // CANARY_EVERY) % len(canaries)]
                ref = self.reference[k, s]
                dev = [self.measure_final(ref["hash"], k, s, "canary")["med_ns"] / ref["med_ns"] - 1]
                if abs(dev[0]) > DRIFT:
                    dev.append(self.measure_final(ref["hash"], k, s, "canary")["med_ns"] / ref["med_ns"] - 1)
                if all(abs(d) > DRIFT for d in dev):
                    self.log(f"canary {k} {s} drifted {100 * dev[-1]:+.1f}%: re-measuring {len(block_jobs)} jobs")
                    with open(self.timings, "a") as f:
                        f.write(json.dumps({"type": "invalidate", "session": self.id, "block": self.block}) + "\n")
                    queue.extend((j, 1) for j in block_jobs)
                    finished -= len(block_jobs)
                self.block += 1
                block_jobs = []
        self.block += 1


def population():
    """Passing programs timed ok at both sizes in the main runs: {stratum: {(hash, kernel): info}}"""
    from desc_perf import Data
    out, data = {}, {}
    for name, perf in SETS:
        d = Data(perf, "med")
        data[name] = d
        files = {}
        for p in d.programs:
            if p["run"] != "baseline" and p.get("hash") and p.get("file"):
                files.setdefault((p["hash"], p["kernel"]), os.path.join(p["run_dir"], "code", os.path.basename(p["file"])))
        pop = {}
        for (h, k, s), r in d.job.items():
            if s == "small" and r["status"] == "ok" and d.job.get((h, k, "large"), {}).get("status") == "ok" \
                    and (h, k) in files:
                pop[h, k] = {"file": files[h, k], "perf": perf,
                             "main": {sz: {key: d.job[h, k, sz][key] for key in ("med_ns", "session", "block", "time")}
                                      for sz in SIZES}}
        out[name] = pop
    return out, data


def allocation(sizes, n):
    total = sum(sizes.values())
    exact = {k: n * v / total for k, v in sizes.items()}
    alloc = {k: int(v) for k, v in exact.items()}
    for k in sorted(exact, key=lambda k: exact[k] - alloc[k], reverse=True)[:n - sum(alloc.values())]:
        alloc[k] += 1
    return alloc


def draw(pop, builder, n, seed):
    """stratified sample, proportional to the number of programs per stratum; a program whose rebuilt object differs
    from the one timed in the main run (another compiler version for C answers) is skipped for the next one"""
    rng = random.Random(seed)
    alloc = allocation({k: len(v) for k, v in pop.items()}, n)
    chosen, skipped = {}, collections.Counter()
    for name in pop:
        keys = sorted(pop[name])
        rng.shuffle(keys)
        chosen[name] = []
        for h, k in keys:
            if len(chosen[name]) == alloc[name]:
                break
            built, err = builder.answer(pop[name][h, k]["file"])
            if built != h:
                skipped[name] += 1
                continue
            chosen[name].append((h, k))
    return alloc, chosen, skipped


def repeat(a):
    pop, data = population()
    kernels_all = sorted({k for p in pop.values() for _, k in p})
    s = Session(a.out, a.core, kernels_all)
    s.log(f"session {s.id} on {s.env['host']} core {a.core}, kernel {s.env['kernel']}, {s.env['gcc']}")
    s.log("population (passing programs timed ok at both sizes in the main runs): "
          + ", ".join(f"{n} {len(p)}" for n, p in pop.items()))
    alloc, chosen, skipped = draw(pop, s.builder, a.repeat_programs, a.seed)
    d_alloc, d_chosen, d_skipped = draw(pop, s.builder, a.drift_programs, a.seed)
    s.log(f"repeat sample {alloc}, skipped for a different rebuilt object {dict(skipped)}")
    s.log(f"drift sample {d_alloc}, skipped for a different rebuilt object {dict(d_skipped)}")
    with open(os.path.join(a.out, "sample.json"), "w") as f:
        json.dump({"seed": a.seed, "population": {n: len(p) for n, p in pop.items()},
                   "repeat": [{"set": n, "hash": h, "kernel": k, **pop[n][h, k]} for n in chosen for h, k in chosen[n]],
                   "drift": [{"set": n, "hash": h, "kernel": k, **pop[n][h, k]} for n in d_chosen for h, k in d_chosen[n]]},
                  f, indent=1)
    kernels = sorted({k for c in (chosen, d_chosen) for v in c.values() for _, k in v})
    perf_run.ONLY_KERNELS = set(kernels)
    perf_run.warm_up(s.builder, s.machine, s.log)
    s.times_reference(kernels)
    rng = random.Random(a.seed)
    flat = [(h, k) for v in chosen.values() for h, k in v]
    for rep in (1, 2):
        items = [(h, k, size, {"pass": rep}) for h, k in flat for size in SIZES]
        rng.shuffle(items)
        s.run_queue(items, "repeat", rng)
    items = [(h, k, size, {}) for v in d_chosen.values() for h, k in v for size in SIZES]
    rng.shuffle(items)
    s.run_queue(items, "drift", rng)
    s.times_reference(kernels, "baseline_end")
    s.log("done")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("command", choices=["repeat"])
    p.add_argument("--out", required=True)
    p.add_argument("--core", type=int, default=20)
    p.add_argument("--seed", type=int, default=0)
    p.add_argument("--repeat-programs", type=int, default=200)
    p.add_argument("--drift-programs", type=int, default=50)
    a = p.parse_args()
    repeat(a)


if __name__ == "__main__":
    main()
