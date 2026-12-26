#!/usr/bin/env python3
# Report of a perf_session.py repeat session
#   1. same binary timed twice in the session (role "repeat", pass 1 and 2): relative difference
#   2. a random sample of main timings timed again (role "drift"): how far the times moved since the main sessions,
#      per main session (and so per kernel version), as raw time ratio and normalised by gcc -O2 of each session
# usage: python3 scripts/analyze/repeat_report.py DIR > DIR/report.md
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import collections
import json
import statistics
import sys
import os

from perf_run import REFERENCE, SIZES, final, load_timings, valid_rows  # noqa: E402
from perf_session import SETS  # noqa: E402


def pct(x, n):
    return f"{100 * x / n:.1f}%" if n else "-"


def quantiles(xs):
    xs = sorted(xs)
    q = lambda f: xs[min(len(xs) - 1, int(f * len(xs)))]
    return f"median {100 * statistics.median(xs):.2f}%, 90th {100 * q(0.9):.2f}%, max {100 * xs[-1]:.2f}%"


def reference_series(rows, ref_hash):
    out = collections.defaultdict(list)
    for r in rows:
        if r["role"] in ("baseline", "canary", "baseline_end") and r["status"] == "ok" and not r["contended"] \
                and r["hash"] in ref_hash.get(r["kernel"], ()):
            out[r["session"], r["kernel"], r["size"]].append(r["med_ns"])
    return out


def main():
    d = sys.argv[1]
    rows = load_timings(d)
    envs = [r for r in rows if r.get("type") == "env"]
    sample = json.load(open(os.path.join(d, "sample.json")))
    new = valid_rows(rows)
    session = envs[-1]["session"]
    print(f"# Repeat session {session}\n")
    e = envs[-1]
    print(f"{e['host']} core {e['core']}, kernel {e['kernel']}, {e['gcc']}, {e['clang']}, microcode {e['microcode']}, "
          f"boost {e['boost']}, governor {e['governor']}\n")
    print(f"Sample: seed {sample['seed']}, population {sample['population']}.\n")

    # 1. same binary twice
    by = collections.defaultdict(dict)
    sets = {(p["hash"], p["kernel"]): p["set"] for p in sample["repeat"]}
    for r in new:
        if r["role"] == "repeat" and final(r):
            by[r["hash"], r["kernel"], r["size"]][r["pass"]] = r
    pairs = [(k, v[1], v[2]) for k, v in by.items() if 1 in v and 2 in v and v[1]["status"] == "ok" == v[2]["status"]]
    bad = [(k, v) for k, v in by.items() if not (1 in v and 2 in v and v[1]["status"] == "ok" == v[2]["status"])]
    diff = lambda a, b: abs(b["med_ns"] / a["med_ns"] - 1)
    ds = [diff(a, b) for _, a, b in pairs]
    print("## Same binary, timed twice in one session\n")
    print(f"{len(sample['repeat'])} programs, {len(pairs)} (program, size) pairs with both timings ok "
          f"({len(bad)} pairs without; {sum(a['contended'] or b['contended'] for _, a, b in pairs)} pairs include a "
          "timing flagged contended after 5 tries).\n")
    print("Relative difference |t2 / t1 - 1| of the median time of the two processes (t1 = first pass, t2 = second pass).\n")
    print(f"- all pairs: {quantiles(ds)}; within 1%: {sum(x <= 0.01 for x in ds)} of {len(ds)} ({pct(sum(x <= 0.01 for x in ds), len(ds))}); "
          f"within 2%: {pct(sum(x <= 0.02 for x in ds), len(ds))}; within 5%: {pct(sum(x <= 0.05 for x in ds), len(ds))}")
    per_prog = collections.defaultdict(list)
    for (h, k, s), a, b in pairs:
        per_prog[h, k].append(diff(a, b))
    worst = [max(v) for v in per_prog.values()]
    print(f"- per program, the larger of its two sizes: {quantiles(worst)}; within 1%: {pct(sum(x <= 0.01 for x in worst), len(worst))} "
          f"of {len(worst)} programs")
    print(f"- by pass: mean t2/t1 - 1 = {100 * statistics.mean(b['med_ns'] / a['med_ns'] - 1 for _, a, b in pairs):+.2f}% "
          f"(a trend between the passes would show here)")
    print("\n| group | pairs | median | within 1% | within 5% | max |\n|---|---|---|---|---|---|")
    groups = collections.defaultdict(list)
    for (h, k, s), a, b in pairs:
        groups["set " + sets[h, k]].append(diff(a, b))
        groups["size " + s].append(diff(a, b))
    for g, v in sorted(groups.items()):
        print(f"| {g} | {len(v)} | {100 * statistics.median(v):.2f}% | {pct(sum(x <= 0.01 for x in v), len(v))} | "
              f"{pct(sum(x <= 0.05 for x in v), len(v))} | {100 * max(v):.1f}% |")
    print("\nLargest differences:\n\n| kernel | size | set | t1 ms | t2 ms | diff |\n|---|---|---|---|---|---|")
    for (h, k, s), a, b in sorted(pairs, key=lambda p: -diff(p[1], p[2]))[:10]:
        print(f"| {k} | {s} | {sets[h, k]} | {a['med_ns'] / 1e6:.4g} | {b['med_ns'] / 1e6:.4g} | {100 * diff(a, b):.1f}% |")
    if bad:
        print("\nPairs without two ok timings: " + ", ".join(f"{k[1]} {k[2]} {k[0][:8]}" for k, _ in bad[:20]))

    # reference stability inside the session
    here = [r for r in new if r["session"] == session]
    ref_new = {}
    for r in here:
        if r["role"] in ("baseline", "baseline_end", "canary") and r["status"] == "ok":
            ref_new.setdefault(r["kernel"], set()).add(r["hash"])
    ser = reference_series(here, ref_new)
    moves = []
    for (sess, k, s), xs in ser.items():
        starts = [r["med_ns"] for r in here if r["role"] == "baseline" and r["kernel"] == k and r["size"] == s and r["hash"] in ref_new[k]]
        ends = [r["med_ns"] for r in here if r["role"] == "baseline_end" and r["kernel"] == k and r["size"] == s]
        if starts and ends:
            moves.append(abs(ends[0] / starts[0] - 1))
    canary = [r for r in here if r["role"] == "canary"]
    print(f"\ngcc -O2 reference at the end vs at the start of the session: {len(moves)} kernel-size pairs, "
          f"{quantiles(moves) if moves else '-'}; {len(canary)} canary measurements.\n")

    # 2. drift
    print("## Main timings timed again in this session\n")
    main_ref_hash, main_rows, main_env = {}, {}, {}
    for name, perf in SETS:
        mr = load_timings(perf)
        main_env.update({r["session"]: r for r in mr if r.get("type") == "env"})
        main_rows[name] = [r for r in valid_rows(mr)]
        progs = [json.loads(l) for l in open(os.path.join(perf, "programs.jsonl"))]
        for p in progs:
            if p["run"] == "baseline" and p["variant"] == REFERENCE and p.get("hash"):
                main_ref_hash.setdefault(p["kernel"], set()).add(p["hash"])
    main_ref = {}
    for name in main_rows:
        for key, xs in reference_series(main_rows[name], main_ref_hash).items():
            main_ref[key] = statistics.median(xs)
    new_ref = {(k, s): statistics.median(xs) for (_, k, s), xs in ser.items()}
    same_hash = sum(1 for k in ref_new if ref_new[k] & main_ref_hash.get(k, set()))
    print(f"gcc -O2 reference object identical to the main runs' in {same_hash} of {len(ref_new)} kernels.\n")
    drift = {(r["hash"], r["kernel"], r["size"]): r for r in new if r["role"] == "drift" and final(r) and r["status"] == "ok"}
    recs = []
    for p in sample["drift"]:
        for s in SIZES:
            r = drift.get((p["hash"], p["kernel"], s))
            if not r:
                continue
            m = p["main"][s]
            sess = m["session"]
            rm = main_ref.get((sess, p["kernel"], s))
            rn = new_ref.get((p["kernel"], s))
            if not (rm and rn):
                continue
            raw = r["med_ns"] / m["med_ns"]
            norm = (r["med_ns"] / rn) / (m["med_ns"] / rm)
            recs.append({"set": p["set"], "kernel": p["kernel"], "size": s, "session": sess,
                         "os": main_env[sess]["kernel"], "raw": raw, "norm": norm, "ref": rn / rm})
    print(f"{len(sample['drift'])} programs, {len(recs)} (program, size) pairs re-timed.\n")
    print("raw = time now / time in the main run; ref = gcc -O2 now / gcc -O2 in the main run's session; "
          "normalised = raw / ref (speed over gcc -O2 now vs then, the quantity the speed results combine).\n")
    print("| group | pairs | median raw | median abs. dev. raw | median ref | median abs. dev. normalised | max abs. dev. normalised | normalised outside 5% |")
    print("|---|---|---|---|---|---|---|---|")
    def row(label, rs):
        if not rs:
            return
        print(f"| {label} | {len(rs)} | {statistics.median(r['raw'] for r in rs):.3f} | "
              f"{100 * statistics.median(abs(r['raw'] - 1) for r in rs):.2f}% | {statistics.median(r['ref'] for r in rs):.3f} | "
              f"{100 * statistics.median(abs(r['norm'] - 1) for r in rs):.2f}% | {100 * max(abs(r['norm'] - 1) for r in rs):.1f}% | "
              f"{sum(abs(r['norm'] - 1) > 0.05 for r in rs)} |")
    row("all", recs)
    for s in SIZES:
        row("size " + s, [r for r in recs if r["size"] == s])
    for n in sorted({r["set"] for r in recs}):
        row("set " + n, [r for r in recs if r["set"] == n])
    for sess in sorted({r["session"] for r in recs}):
        rs = [r for r in recs if r["session"] == sess]
        row(f"main session {sess} (kernel {rs[0]['os']})", rs)
    print("\nLargest normalised deviations:\n\n| kernel | size | set | main session | normalised | raw | ref |\n|---|---|---|---|---|---|---|")
    for r in sorted(recs, key=lambda r: -abs(r["norm"] - 1))[:10]:
        print(f"| {r['kernel']} | {r['size']} | {r['set']} | {r['session']} | {r['norm']:.3f} | {r['raw']:.3f} | {r['ref']:.3f} |")
    print("\ngcc -O2 reference, now over main run (same session as the program), geomean per kernel and size, largest moves:\n")
    byk = collections.defaultdict(list)
    for r in recs:
        byk[r["kernel"], r["size"]].append(r["ref"])
    print("| kernel | size | ref now / then (median over programs) |\n|---|---|---|")
    for (k, s), v in sorted(byk.items(), key=lambda kv: -abs(statistics.median(kv[1]) - 1))[:10]:
        print(f"| {k} | {s} | {statistics.median(v):.3f} |")


if __name__ == "__main__":
    main()
