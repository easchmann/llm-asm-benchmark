#!/usr/bin/env python3
# Speed of each variant against Claude Opus 5 (thinking) on the same cells (matched reference)
# usage: python3 scripts/analyze/speed_matched.py   (writes results/analysis/speed_matched/matched.json and report.md)
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import collections
import json
import os

import speed_common as t
from desc_perf import bootstrap, geomean

OUT = os.path.join(t.RESULTS, "analysis", "speed_matched")
os.makedirs(OUT, exist_ok=True)
data, cells = t.load()
ref = {(c["kernel"], c["level"], c["repeat"]): c for c in t.select(cells, t.CL, "claude-opus-5@thinking-on")}
ps = {}
rows = []
for lab, run, m in t.SPEED_VARIANTS[1:]:
    cs = [c for c in t.select(cells, run, m) if c["passed"] and c["hash"]]
    row = {"variant": lab, "passed": len(cs)}
    for s in t.SIZES:
        pairs = collections.defaultdict(list)
        timed = [c for c in cs if c[s]]
        miss_ref = 0
        for c in timed:
            r = ref.get((c["kernel"], c["level"], c["repeat"]))
            if not r or not r[s]:
                miss_ref += 1
                continue
            o = t.o3(data, c["kernel"], s)
            pairs[c["kernel"]].append((c[s] / o, r[s] / o))
        n = sum(map(len, pairs.values()))
        stat = lambda i: (lambda bk: geomean(geomean(p[i] for p in v) for v in bk.values() if v))
        own_all = geomean(geomean(c[s] / t.o3(data, k, s) for c in timed if c["kernel"] == k) for k in {c["kernel"] for c in timed})
        d = {"cells": n, "kernels": len(pairs), "out": len(cs) - n, "out_opus": miss_ref, "own": stat(0)(pairs), "opus": stat(1)(pairs), "unmatched": own_all}
        if len(pairs) >= 5:
            d["ratio"] = bootstrap(pairs, lambda bk: stat(0)(bk) / stat(1)(bk))
        row[s] = d
    rows.append(row)
json.dump(rows, open(os.path.join(OUT, "matched.json"), "w"), indent=1)
ci = lambda d: f"{d['ratio'][0]:.2f} [{d['ratio'][1]:.2f}, {d['ratio'][2]:.2f}]" if "ratio" in d else "-"
opus = [c for c in t.select(cells, t.CL, "claude-opus-5@thinking-on") if c["passed"] and c["hash"]]
opus_all = {s: geomean(geomean(c[s] / t.o3(data, k, s) for c in opus if c["kernel"] == k and c[s])
                       for k in {c["kernel"] for c in opus if c[s]}) for s in t.SIZES}
md = ["# Speed against a matched reference",
      "",
      "Speed of each variant against Claude Opus 5 (thinking) on the same cells. variant and Opus 5: geomean speedup "
      "over gcc -O3 -march=native of the variant and of Opus 5 on exactly the cells the variant passes (kernel, level, "
      "repeat; mean of log speedups within a kernel, then geomean over kernels). ratio: variant / Opus 5 with a paired "
      "95% bootstrap interval over kernels (2000 resamples; none for fewer than 5 kernels). n/k/out: cells and kernels "
      "compared, and passing cells left out (no timed program at that size, for the variant or for Opus 5). all cells: "
      "the variant's speedup over all its passing cells.",
      "",
      f"Opus 5 over all its passing cells: {opus_all['small']:.2f} small, {opus_all['large']:.2f} large.",
      ""]
for s in t.SIZES:
    md += [f"## {s}", "", "| variant | n/k/out | variant | Opus 5 | ratio | all cells |", "|---|---|---|---|---|---|"]
    for r in rows:
        d = r[s]
        md.append(f"| {r['variant']} | {d['cells']}/{d['kernels']}/{d['out']} | {d['own']:.2f} | {d['opus']:.2f} | {ci(d)} "
                  f"| {d['unmatched']:.2f} |")
    md.append("")
open(os.path.join(OUT, "report.md"), "w").write("\n".join(md))
for s in t.SIZES:
    order = lambda key: [r["variant"] for r in sorted(rows, key=lambda r: -key(r[s]))]
    a, b = order(lambda d: d["own"]), order(lambda d: d["own"] / d["opus"])
    print(s, "rank changes by ratio vs own geomean:", [(v, a.index(v) + 1, b.index(v) + 1) for v in a if a.index(v) != b.index(v)])
    print(s, "Opus 5 matched range", min(r[s]["opus"] for r in rows), max(r[s]["opus"] for r in rows),
          "ratio range", min(r[s]["own"] / r[s]["opus"] for r in rows), max(r[s]["own"] / r[s]["opus"] for r in rows))
    big = max(rows, key=lambda r: abs(r[s]["opus"] / opus_all[s] - 1))
    print("  largest shift of Opus 5 from its overall speed", big["variant"], big[s]["opus"])
    print("  total left out", sum(r[s]["out"] for r in rows), "of which Opus 5 missing", sum(r[s]["out_opus"] for r in rows))
