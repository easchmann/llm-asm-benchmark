import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import collections
import json
import os
import statistics
import sys

import speed_common as t
from perf_run import load_timings, valid_rows
from desc_perf import bootstrap, geomean, kernel_geomean

XDIR = os.path.join(t.SESSIONS, "xform", "perf")
ORDER = ["2mm", "3mm", "trmm", "gemm", "syrk", "bicg", "mvt", "atax", "gemver", "gesummv", "sort8", "dot", "nrm2"]
COMPILERS = {"gcc -O3": "gcc-O3-native", "gcc -O3 -ffast-math": "gcc-O3-native-fastmath", "clang -O3": "clang-O3-native"}


def control_times():
    rows = load_timings(XDIR)
    good = [r for r in valid_rows(rows) if r["role"] in ("baseline", "canary", "baseline_end") and r["status"] == "ok"
            and not r["contended"]]
    programs = [json.loads(l) for l in open(os.path.join(XDIR, "programs.jsonl"))]
    vh = {(p["kernel"], p["variant"]): p["hash"] for p in programs if p["run"] == "baseline" and p.get("hash")}
    series = collections.defaultdict(list)
    for r in good:
        series[r["hash"], r["kernel"], r["size"]].append(r["med_ns"])
    med = lambda k, v, s: statistics.median(series[vh[k, v], k, s]) if (k, v) in vh and series.get((vh[k, v], k, s)) else None
    kernels = [k for k in ORDER if (k, "gcc-O2-v3") in vh]
    ref = {(k, s): med(k, "gcc-O2-v3", s) for k in kernels for s in t.SIZES}
    builds = {k: [v for kk, v in vh if kk == k and v not in ("gcc-O2-v3", "gcc-O2-scalar", "hand", "gcc-O3-native", "gcc-O3-native-fastmath", "clang-O3-native")]
              for k in kernels}
    def control(k, s, compiler=None):
        names = [v for v in ["gcc-O3-native", "gcc-O3-native-fastmath", "clang-O3-native"] + builds[k]
                 if compiler is None or v == compiler or v.endswith("-" + compiler)]
        c = {v: med(k, v, s) for v in names if med(k, v, s)}
        b = min(c, key=c.get)
        return c[b], b
    return kernels, ref, control


def analyse(data, cells, models, kernels, ref, control):
    sz = t.SIZES
    ctl_speed = {(k, s): ref[k, s] / control(k, s)[0] for k in kernels for s in sz}
    res = {"kernels": kernels, "xc_o3": {s: {k: ctl_speed[k, s] / t.o3(data, k, s) for k in kernels} for s in sz}}
    res["xc_o3_ci"] = {s: bootstrap({k: [res["xc_o3"][s][k]] for k in kernels}, kernel_geomean) for s in sz}
    res["model"] = {}
    for label, run, model in models:
        cs = t.select(cells, run, model)
        pk = {s: t.per_kernel(cs, s) for s in sz}
        o3 = {s: {k: pk[s].get(k, float("nan")) / t.o3(data, k, s) for k in kernels} for s in sz}
        xc = {s: {k: pk[s].get(k, float("nan")) / ctl_speed[k, s] for k in kernels} for s in sz}
        m = {"o3": o3, "xc": xc}
        ci = lambda d, s: bootstrap({k: [v] for k, v in d[s].items() if v == v}, kernel_geomean)
        m["xc_ci"] = {s: ci(xc, s) for s in sz}
        m["o3_ci"] = {s: ci(o3, s) for s in sz}
        m["n_missing"] = {s: [k for k in kernels if k not in pk[s]] for s in sz}
        fixed = {}
        for cname, comp in COMPILERS.items():
            fixed[cname] = {}
            for s in sz:
                cl = {k: ref[k, s] / control(k, s, comp)[0] for k in kernels}
                fixed[cname][s] = geomean(pk[s][k] / cl[k] for k in kernels if k in pk[s])
        m["fixed"] = fixed
        best = {}
        for s in sz:
            b = {k: max((c[s] for c in cs if c["kernel"] == k and c["passed"] and c[s]), default=None) for k in kernels}
            best[s] = {"ratio": {k: (b[k] / ctl_speed[k, s] if b[k] else float("nan")) for k in kernels},
                       "geomean": geomean(b[k] / ctl_speed[k, s] for k in kernels if b[k])}
        m["best"] = best
        res["model"][label] = m
    return res


if __name__ == "__main__":
    data, cells = t.load()
    kernels, ref, control = control_times()
    models = t.FIVE
    res = analyse(data, cells, models, kernels, ref, control)
    json.dump(res, open(sys.argv[1], "w"), indent=1)
