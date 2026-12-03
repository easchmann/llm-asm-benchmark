#!/usr/bin/env python3
# Code-layout sensitivity. The same objects (identical stripped hashes) were timed twice on supercomp01a core 20:
# session 1 linked them with the counter harness at whatever address resulted, session 2 padded them so that the entry
# point has the same address mod 64 as in the perf_run.py binaries. Reports time ratio session1 / session2 per program.
# usage: python3 -I scripts/layout_measure.py OLD_PERF NEW_PERF SELECTION > layout.md
import collections
import json
import statistics
import sys


def load(perf):
    t = collections.defaultdict(list)
    meta = {}
    ins = collections.defaultdict(list)
    for line in open(f"{perf}/counters.jsonl"):
        r = json.loads(line)
        if r["type"] != "counters" or r["status"] != "ok":
            continue
        k = r["kernel"], r["hash"], r["size"]
        t[k].append(r["med_ns"])
        if r["group"] == "A":
            ins[k].append(r["counters"]["instructions"])
        if "entry_mod64" in r:
            meta[r["kernel"], r["hash"]] = (r["pad"], r["entry_mod64"])
    return ({k: statistics.median(v) for k, v in t.items()}, {k: statistics.median(v) for k, v in ins.items()}, meta)


def main():
    old, new, sel = sys.argv[1:4]
    t1, i1, _ = load(old)
    t2, i2, meta = load(new)
    lab = {(s["kernel"], s["hash"]): f"{s['label']} {s['role']}" for s in json.load(open(sel))}
    rows = []
    for k in sorted(set(t1) & set(t2)):
        rows.append((t1[k] / t2[k], i1[k] / i2[k] if k in i1 and k in i2 else None, k))
    ratios = sorted(r for r, _, _ in rows)
    print("# Code-layout sensitivity (same machine code, different link address)\n")
    print(f"{len(rows)} (program, size) pairs. Time ratio session 1 (unmatched layout) / session 2 (entry point at the "
          f"perf_run.py address mod 64): median {statistics.median(ratios):.3f}, min {ratios[0]:.3f}, max "
          f"{ratios[-1]:.3f}; outside +-5%: {sum(abs(r - 1) > 0.05 for r in ratios)}, outside +-10%: "
          f"{sum(abs(r - 1) > 0.10 for r in ratios)}, outside +-20%: {sum(abs(r - 1) > 0.20 for r in ratios)}.\n")
    ir = [x for _, x, _ in rows if x]
    print(f"Instruction-count ratio: min {min(ir):.4f}, max {max(ir):.4f} (the work is the same).\n")
    by = collections.defaultdict(list)
    for r, _, (kernel, h, size) in rows:
        by["baseline" if "baseline" in lab.get((kernel, h), "") else "LLM"].append(r)
    for g, v in sorted(by.items()):
        print(f"- {g}: {len(v)} pairs, outside +-5%: {sum(abs(x - 1) > 0.05 for x in v)}, max |dev| "
              f"{max(abs(x - 1) for x in v) * 100:.0f}%")
    print("\n| ratio | kernel | size | program | pad (B) | entry mod 64 |\n|---|---|---|---|---|---|")
    for r, _, (kernel, h, size) in sorted(rows, key=lambda x: -abs(x[0] - 1)):
        if abs(r - 1) > 0.05:
            pad, mod = meta.get((kernel, h), (None, None))
            print(f"| {r:.3f} | {kernel} | {size} | {lab.get((kernel, h), h)} | {pad} | {mod} |")


if __name__ == "__main__":
    main()
