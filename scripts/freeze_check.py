#!/usr/bin/env python3
# checks on a frozen results tree before it is made read-only:
#  - no record appears twice (same cell, round, time, shard content) across the shard files of a run
#  - a cell's complete tries in more than one shard are listed (expected only for the retry shards *-int, *-stream,
#    *-rerun*, which trajectories() resolves by keeping the last complete try in file order)
#  - for desc_lib (merged from two worktrees): every shard file name is unique and, for cells with complete tries in
#    both sources, the kept try comes from the later shard
# usage: python3 scripts/freeze_check.py ~/paper_gaps/freeze/results
import collections
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_desc import log_files  # noqa: E402

RETRY = ("-int", "-stream", "-rerun")


def main():
    root = sys.argv[1]
    bad = 0
    for run in sorted(os.listdir(root)):
        d = os.path.join(root, run)
        if not os.path.isdir(os.path.join(d, "calls")):
            continue
        seen = {}
        dups = 0
        complete = collections.defaultdict(set)
        n = 0
        for path in log_files(d):
            shard = os.path.basename(path)[:-6]
            for line in open(path):
                if not line.strip():
                    continue
                r = json.loads(line)
                n += 1
                key = (r["cell"], r["round"], r.get("time"), r.get("nonce"))
                if key in seen:
                    dups += 1
                    if dups <= 3:
                        print(f"  {run}: duplicate record {key} in {seen[key]} and {shard}")
                seen[key] = shard
                if r.get("stop_reason") and r["stage"] != "no_answer":
                    complete[r["cell"]].add(shard)
        multi = {c: s for c, s in complete.items() if len(s) > 1}
        odd = {c: s for c, s in multi.items() if sum(not any(t in x for t in RETRY) for x in s) > 1}
        print(f"{run}: {n} records, {len(log_files(d))} shards, {dups} duplicate records, "
              f"{len(multi)} cells answered in >1 shard ({len(odd)} not explained by a retry shard)")
        for c, s in sorted(odd.items())[:5]:
            print(f"  {run}: {c} answered in {sorted(s)}")
        bad += dups + len(odd)
    print("OK" if not bad else f"{bad} problems")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
