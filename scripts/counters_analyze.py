#!/usr/bin/env python3
# Tables from the counter session of counters_measure.py
#   1. counters per unit of work for the best LLM answers vs gcc -O3, clang -O3 and OpenBLAS (both sizes)
#   2. summary vs gcc -O3: instruction factor, IPC factor, miss ratios (geomean over kernels)
#   3. BLAS-3 at the large size: misses per flop and achieved bandwidth, best and median LLM answers vs OpenBLAS
# usage: python3 -I scripts/counters_analyze.py --perf ~/paper_gaps/counters/perf --sel ~/paper_gaps/counters/selection.json \
#            [--tex ~/paper_gaps/counters/tables.tex] > ~/paper_gaps/counters/counters.md
import argparse
import collections
import json
import math
import statistics

SIZE = {"2mm": {"small": (64, 72, 56, 80), "large": (800, 850, 750, 900)},
        "3mm": {"small": (64, 72, 56, 80, 60), "large": (700, 750, 650, 800, 680)},
        "gemm": {"small": (96, 112, 80), "large": (1000, 1100, 900)},
        "syrk": {"small": (96, 80), "large": (1200, 1000)},
        "trmm": {"small": (96, 112), "large": (1200, 1300)},
        "bicg": {"small": (130, 110), "large": (4200, 3800)},
        "dot": {"small": (8192,), "large": (16 << 20,)},
        "sort8": {"small": (8192,), "large": (16 << 20,)}}
BLAS3 = ["gemm", "2mm", "3mm", "syrk", "trmm"]
KERNELS = ["2mm", "3mm", "gemm", "syrk", "trmm", "bicg", "dot", "sort8"]
LLM = ["Claude Opus 5", "Claude Opus 5.5", "Kimi-K3", "Kimi-K3.1-Pro"]
BASE = ["gcc-O3-native", "clang-O3-native", "openblas", "gcc-O2-v3", "gcc-O3-native-fastmath"]
SHORT = {"gcc-O3-native": "gcc -O3", "clang-O3-native": "clang -O3", "openblas": "OpenBLAS", "gcc-O2-v3": "gcc -O2",
         "gcc-O3-native-fastmath": "gcc -O3 -ffast-math"}


def work(kernel, size):
    d = SIZE[kernel][size]
    if kernel == "2mm":
        ni, nj, nk, nl = d
        return 2 * ni * nj * nk + 2 * ni * nl * nj, "flop"
    if kernel == "3mm":
        ni, nj, nk, nl, nm = d
        return 2 * (ni * nj * nk + nj * nl * nm + ni * nl * nj), "flop"
    if kernel == "gemm":
        ni, nj, nk = d
        return 2 * ni * nj * nk, "flop"
    if kernel == "syrk":
        n, m = d
        return n * (n + 1) * m, "flop"
    if kernel == "trmm":
        m, n = d
        return m * (m - 1) * n, "flop"
    if kernel == "bicg":
        m, n = d
        return 4 * m * n, "flop"
    if kernel == "dot":
        return 2 * d[0], "flop"
    return d[0], "element"


def geomean(xs):
    xs = [x for x in xs if x and x > 0 and math.isfinite(x)]
    return math.exp(sum(map(math.log, xs)) / len(xs)) if xs else float("nan")


def load(perf):
    rows = [json.loads(l) for l in open(f"{perf}/counters.jsonl") if l.strip()]
    env = [r for r in rows if r["type"] == "env"]
    data = collections.defaultdict(lambda: collections.defaultdict(list))   # (kernel, hash, size) -> field -> values
    bad = collections.Counter()
    scale = {e["session"]: e.get("df_scale", 1.0) for e in env}
    for r in rows:
        if r["type"] != "counters":
            continue
        if r["status"] != "ok" or r.get("multiplexed") or r.get("counters_failed") or r["contended"]:
            bad[r["status"], bool(r.get("multiplexed")), bool(r["contended"])] += 1
            if r["status"] != "ok":
                continue
            if r.get("multiplexed") or r.get("counters_failed"):
                continue
        key = r["kernel"], r["hash"], r["size"]
        d = data[key]
        d["med_ns"].append(r["med_ns"])
        d["mean_ns"].append(r["mean_ns"])
        d["rep_ns", r["rep"]].append(r["med_ns"])
        chans = [k for k in r["counters"] if k.startswith("df")]
        for k, v in r["counters"].items():
            if v is None or k.startswith("df"):
                continue
            if k in ("cycles", "instructions") and r["group"] != "A":
                d[k + "_" + r["group"]].append(v)
                continue
            d[k].append(v)
        if chans and all(r["means"].get(k) is not None for k in chans):
            lines = scale.get(r["session"], 1.0) * sum(r["means"][k] for k in chans)
            d["dram_lines"].append(lines)
            d["dram_gbs"].append(64 * lines / r["mean_ns"])
        if r["means"].get("l3_access") is not None:
            d["l3_gbs"].append(64 * r["means"]["l3_access"] / r["mean_ns"])
    return env, data, bad


def med(d, k):
    v = d.get(k)
    return statistics.median(v) if v else None


def fmt(x, digits=3):
    if x is None or (isinstance(x, float) and not math.isfinite(x)):
        return "-"
    if x == 0:
        return "0"
    if abs(x) >= 1000 or abs(x) < 0.01:
        return f"{x:.2e}"
    return f"{x:.{digits}g}"


def table(head, rows):
    print("| " + " | ".join(head) + " |")
    print("|" + "---|" * len(head))
    for r in rows:
        print("| " + " | ".join(map(str, r)) + " |")
    print()


def metrics(d, kernel, size):
    w, unit = work(kernel, size)
    t = med(d, "med_ns")
    cyc, ins = med(d, "cycles"), med(d, "instructions")
    l2 = med(d, "l3_access")   # L3 lookups of the CCX (only this core active) = L2 misses incl. L2 prefetches
    m = {"t": t, "ins": ins, "ipc": ins / cyc if ins and cyc else None, "w": w, "unit": unit,
         "ins_w": ins / w if ins else None, "br_w": (med(d, "branch_misses") or 0) / w,
         "l1_w": (med(d, "l1d_miss") or 0) / w, "l2dc_w": (med(d, "l2_dc_miss") or 0) / w,
         "l2_w": l2 / w if l2 is not None else None,
         "l3_w": med(d, "l3_miss") / w if med(d, "l3_miss") is not None else None,
         "dram_w": 64 * med(d, "dram_lines") / w if med(d, "dram_lines") is not None else None,
         "dram_gbs": med(d, "dram_gbs"), "l3_gbs": med(d, "l3_gbs"),
         "gflops": w / t if t else None, "fp_ratio": med(d, "fp_ops") / w if med(d, "fp_ops") else None,
         "dram_demand": med(d, "dram_demand"), "dram_hwpf": med(d, "dram_hwpf")}
    for k in ("branch_misses", "l1d_miss", "l2_dc_miss", "l3_access", "l3_miss"):
        m[k] = med(d, k)
    m["dram_bytes"] = 64 * med(d, "dram_lines") if med(d, "dram_lines") is not None else None
    reps = [statistics.median(v) for k, v in d.items() if isinstance(k, tuple) and k[0] == "rep_ns"]
    m["rep_spread"] = (max(reps) / min(reps) - 1) if len(reps) > 1 else None
    return m


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--perf", required=True)
    p.add_argument("--sel", required=True)
    p.add_argument("--tex")
    a = p.parse_args()
    sel = json.load(open(a.sel))
    env, data, bad = load(a.perf)
    prog = {}
    for s in sel:
        prog[s["kernel"], s["label"], s["role"]] = s["hash"]

    def get(kernel, label, role, size):
        h = prog.get((kernel, label, role))
        d = data.get((kernel, h, size)) if h else None
        return metrics(d, kernel, size) if d and d.get("med_ns") else None

    print("# Hardware counters against -O3, and the BLAS-3 explanation\n")
    for e in env:
        print(f"Session {e['session']}: {e['host']} core {e['core']} (node {e['node']}), {e['cpu']}, microcode "
              f"{e['microcode']}, kernel {e['kernel']}, {e['gcc']}, {e['clang']}, THP {e['thp']}, boost {e['boost']}, "
              f"governor {e['governor']}; L3 PMU on cpu {e['l3_cpu']}, Data Fabric on cpu {e['df_cpu']}, DRAM channels of "
              f"counted {e['df_channels']} x scale {e.get('df_scale', 1):.3f} (calibration with a dot stream: {e['df_calibration']}).\n")
    n = sum(len(d["med_ns"]) for d in data.values())
    print(f"{n} usable measurements; excluded or flagged: {dict(bad) or 'none'} (status, multiplexed, contended; "
          "contended rows are kept only after the 5th try, as in perf_run.py).\n")
    print("Events (Zen 2, PPR family 17h model 31h). Core, user mode, this thread: cycles, instructions, branch misses "
          "(generic), L1D read misses (generic L1-dcache-load-misses), L2 demand data misses (0x64/0x08), L2 prefetches "
          "hitting L2 (0x70) / missing L2 and hitting L3 (0x71) / missing L3 (0x72), retired FP ops (0x03/0xff, "
          "merged pair), demand L1D fills from L2 / L3 / DRAM (0x43/0x01, 0x02, 0x48), L1 hardware-prefetch fills "
          "from DRAM (0x5a/0x48). Uncore, all modes: L3 lookups and misses of the core's CCX (amd_l3 0x04/0xff, "
          "0x04/0x01; the other three CPUs of the CCX are idle, which perf_run's busy check enforces), and the Data "
          "Fabric DRAM-channel data beats (64 B, amd_df 0x07+0x40c, umask 0x38; socket-wide, reads and writes); "
          "supercomp01a interleaves memory over all 8 channels, so 4 are counted (the DF has 4 counters) and scaled by "
          "their calibrated share. Three event groups, one process each, "
          "2 repetitions in random order; values are the median over the samples of a process, then over processes. "
          "Not available on Zen 2 per process: L3 misses by core (only per CCX), DRAM bandwidth by core (only per "
          "channel).\n")
    print("L2 misses = L3 lookups of the CCX (demand + prefetch). DRAM = Data Fabric bytes of the node's channels per "
          "call; GB/s from the mean time per call. Work unit: flop (2 per FMA, standard count of the reference) or "
          "element for sort8.\n")

    # 1. per kernel
    for size in ("small", "large"):
        print(f"## Counters per unit of work, {size} size\n")
        rows = []
        for k in KERNELS:
            o3 = get(k, "gcc-O3-native", "baseline", size)
            for label in LLM + BASE[:3]:
                role = "baseline" if label in BASE else "best"
                m = get(k, label, role, size)
                if not m:
                    continue
                rows.append([k, SHORT.get(label, label), f"{o3['t'] / m['t']:.2f}" if o3 else "-",
                             fmt(m["ins_w"]), fmt(m["ipc"]), fmt(m["br_w"]), fmt(m["l1_w"]), fmt(m["l2_w"]),
                             fmt(m["l3_w"]), fmt(m["dram_w"]), fmt(m["dram_gbs"]), fmt(m["fp_ratio"]),
                             f"{100 * m['rep_spread']:.1f}%" if m["rep_spread"] is not None else "-"])
        table(["kernel", "program", "speedup vs gcc -O3", "instr/unit", "IPC", "branch miss/unit", "L1D miss/unit",
               "L2 miss/unit", "L3 miss/unit", "DRAM B/unit", "DRAM GB/s", "FP ops/flop", "rep spread"], rows)

    # 2. summary vs gcc -O3
    print("## Best and median LLM answers against gcc -O3 and clang -O3 (geomean over the 8 kernels)\n")
    print("instruction factor = compiler instructions / LLM instructions; IPC factor = LLM IPC / compiler IPC; "
          "miss ratios LLM / compiler per call ((x + 1) / (y + 1)).\n")
    rows, summary = [], {}
    for comp in ("gcc-O3-native", "clang-O3-native"):
        for label, role in [(l, r) for r in ("best", "median") for l in LLM]:
            for size in ("small", "large"):
                f = collections.defaultdict(list)
                for k in KERNELS:
                    m, c = get(k, label, role, size), get(k, comp, "baseline", size)
                    if not m or not c:
                        continue
                    f["speed"].append(c["t"] / m["t"])
                    f["ins"].append(c["ins"] / m["ins"])
                    f["ipc"].append(m["ipc"] / c["ipc"])
                    for n in ("branch_misses", "l1d_miss", "l3_access", "l3_miss"):
                        if m[n] is not None and c[n] is not None:
                            f[n].append((m[n] + 1) / (c[n] + 1))
                    if m["dram_bytes"] and c["dram_bytes"]:
                        f["dram"].append(m["dram_bytes"] / c["dram_bytes"])
                g = {n: geomean(v) for n, v in f.items()}
                summary[comp, label, role, size] = g
                rows.append([SHORT[comp], f"{label} ({role})", size, len(f["speed"]), fmt(g.get("speed")), fmt(g.get("ins")),
                             fmt(g.get("ipc")), fmt(g.get("branch_misses")), fmt(g.get("l1d_miss")),
                             fmt(g.get("l3_access")), fmt(g.get("l3_miss")), fmt(g.get("dram"))])
    table(["vs", "model (answer)", "size", "kernels", "speedup", "instruction factor", "IPC factor",
           "branch misses", "L1D misses", "L2 misses", "L3 misses", "DRAM bytes"], rows)

    # 3. BLAS-3
    print("## BLAS-3 at the large size: misses per flop and bandwidth, LLM vs OpenBLAS\n")
    print("Per 1000 flop. L2 = L3 lookups (all L2 misses incl. prefetch); L3->L2 GB/s = 64 B x L3 lookups / time.\n")
    rows = []
    blas = {}
    for k in BLAS3:
        for label, role in [(l, r) for l in LLM for r in ("best", "median")] + [("gcc-O3-native", "baseline"),
                                                                                  ("openblas", "baseline")]:
            m = get(k, label, role, "large")
            if not m:
                continue
            blas[k, label, role] = m
            ob = get(k, "openblas", "baseline", "large")
            rows.append([k, SHORT.get(label, label) + ("" if role == "baseline" else f" ({role})"),
                         f"{ob['t'] / m['t']:.2f}" if ob else "-", fmt(m["gflops"]), fmt(m["ipc"]),
                         fmt(1000 * m["ins_w"]), fmt(1000 * m["l1_w"]), fmt(1000 * m["l2_w"]), fmt(1000 * m["l3_w"]),
                         fmt(m["dram_w"]), fmt(m["l3_gbs"]), fmt(m["dram_gbs"])])
    table(["kernel", "program", "speed vs OpenBLAS", "GFLOP/s", "IPC", "instr/kflop", "L1D miss/kflop",
           "L2 miss/kflop", "L3 miss/kflop", "DRAM B/flop", "L3->L2 GB/s", "DRAM GB/s"], rows)

    rows = []
    for label in LLM:
        for role in ("best", "median"):
            f = collections.defaultdict(list)
            for k in BLAS3:
                m, ob = blas.get((k, label, role)), blas.get((k, "openblas", "baseline"))
                if not m or not ob:
                    continue
                f["speed"].append(ob["t"] / m["t"])
                f["ins"].append(m["ins"] / ob["ins"])
                f["ipc"].append(m["ipc"] / ob["ipc"])
                f["l1"].append(m["l1_w"] / ob["l1_w"])
                f["l2"].append(m["l2_w"] / ob["l2_w"])
                f["l3"].append(m["l3_w"] / ob["l3_w"])
                f["dram"].append(m["dram_w"] / ob["dram_w"] if m["dram_w"] and ob["dram_w"] else None)
            g = {n: geomean(v) for n, v in f.items()}
            summary["blas3", label, role] = g
            rows.append([label, role, len(f["speed"]), fmt(g.get("speed")), fmt(g.get("ins")), fmt(g.get("ipc")),
                         fmt(g.get("l1")), fmt(g.get("l2")), fmt(g.get("l3")), fmt(g.get("dram"))])
    print("Geomean over the BLAS-3 kernels, LLM / OpenBLAS (> 1: more than OpenBLAS; speed < 1: slower).\n")
    table(["model", "answer", "kernels", "speed", "instructions", "IPC", "L1D misses", "L2 misses", "L3 misses",
           "DRAM bytes"], rows)
    json.dump({" ".join(map(str, k)): v for k, v in summary.items()}, open(f"{a.perf}/summary.json", "w"), indent=1)

    if a.tex:
        write_tex(a.tex, get)


def write_tex(path, get):
    out = []
    w = out.append
    w("% Counter table, generated by scripts/counters_analyze.py; do not edit by hand")
    w("\\begin{table*}[t]\\centering\\footnotesize")
    w("\\caption{Hardware counters of the fastest answer of each model, gcc and clang \\texttt{-O3 -march=native} and "
      "serial OpenBLAS, per unit of work (flop; element for \\texttt{sort8}) at the large size (small size: supplementary data). "
      "Instructions and misses per unit, IPC, speed relative to gcc \\texttt{-O3}. L2 misses include prefetches "
      "(L3 lookups of the core's CCX); DRAM is bytes moved on the memory channels (Data Fabric counters, reads and "
      "writes). Fastest answer: highest geomean speedup over both sizes among a model's passing answers in the main "
      "runs.}")
    w("\\label{tab:counters-o3}")
    w("\\begin{tabular}{llrrrrrrrr}\\toprule")
    w("kernel & program & speed & instr. & IPC & br.\\ miss & L1D miss & L2 miss & L3 miss & DRAM B \\\\ \\midrule")
    for k in KERNELS:
        for size in ("large",):
            o3 = get(k, "gcc-O3-native", "baseline", size)
            first = True
            for label in ["gcc-O3-native", "clang-O3-native", "openblas"] + LLM:
                m = get(k, label, "baseline" if label in BASE else "best", size)
                if not m:
                    continue
                kk = f"\\texttt{{{k}}}" if first else ""
                first = False
                tex = lambda x: fmt(x).replace("e-0", "e-").replace("e+0", "e")
                w(f"{kk} & {SHORT.get(label, label)} & {o3['t'] / m['t']:.2f} & {tex(m['ins_w'])} & {tex(m['ipc'])} & "
                  f"{tex(m['br_w'])} & {tex(m['l1_w'])} & {tex(m['l2_w'])} & {tex(m['l3_w'])} & {tex(m['dram_w'])} \\\\")
            w("\\addlinespace")
    w("\\bottomrule\\end{tabular}\\end{table*}")
    open(path, "w").write("\n".join(out) + "\n")


if __name__ == "__main__":
    main()
