#!/usr/bin/env python3
# Speed per kernel, against the transformed-C controls and against OpenBLAS, for the five models with the fastest code
# in their default setting (speed_common.FIVE) and Claude Sonnet 5.5:
#   perkernel/   speedup over gcc -O3 -march=native per textbook kernel (geomean over the passing cells), and gcc -O3
#                over gcc -O2
#   xform/       per kernel: fastest C control over gcc -O3 (xC/O3); per model the geomean speed over gcc -O3 (O3) and
#                over the control (xC); intervals, fixed-compiler and best-of values (xform_results.json)
#   lib/         OpenBLAS over gcc -O2 and the models over OpenBLAS per BLAS level and per kernel, overall with a 95%
#                bootstrap interval over kernels (lib_results.json)
# usage: python3 scripts/analyze/speed_kernels.py [--out results/analysis]
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import json
import os

import speed_common as t
import speed_lib as L
import speed_xform as X
from desc_perf import bootstrap, kernel_geomean

FIVE = [t.FIVE[0], t.FIVE[1], t.FIVE[3], t.FIVE[2], t.FIVE[4]]
NAMES = [m[0] for m in FIVE]


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)


def perkernel(data, cells, out):
    models = FIVE + [t.SONNET]
    pk = {(m[0], s): t.per_kernel(t.select(cells, m[1], m[2]), s) for m in models for s in t.SIZES}
    kernels = sorted({c["kernel"] for c in cells})   # the textbook kernels (cells of the textbook runs)
    res, md = {}, ["# Speedup over gcc -O3 -march=native per kernel", "",
                   "Geomean over the passing cells of each model, small (s) and large (l) size. First column pair: gcc "
                   "-O3 -march=native over the scalar -O2 build.", "",
                   "| kernel | gcc -O3 / -O2 s | l | " + " | ".join(f"{m[0]} s | l" for m in models) + " |",
                   "|---|" + "---|---|" * (len(models) + 1)]
    for k in kernels:
        row = {"gcc -O3 / -O2": [data.ref(k, s) / data.base[k, "gcc-O3-native", s] for s in t.SIZES]}
        for m in models:
            row[m[0]] = [pk[m[0], s][k] / t.o3(data, k, s) if k in pk[m[0], s] else None for s in t.SIZES]
        res[k] = row
        md.append(f"| {k} | " + " | ".join("-" if x is None else f"{x:.2f}" for v in row.values() for x in v) + " |")
    missing = {f"{m[0]} {s}": [k for k in kernels if k not in pk[m[0], s]] for m in models for s in t.SIZES}
    missing = {k: v for k, v in missing.items() if v}
    md += ["", f"Kernels without a passing timed cell: {missing or 'none'}", ""]
    write(os.path.join(out, "perkernel", "report.md"), "\n".join(md))
    write(os.path.join(out, "perkernel", "perkernel.json"), json.dumps(res, indent=1))


def xform(data, cells, out):
    kern, ref, control = X.control_times()
    res = X.analyse(data, cells, FIVE, kern, ref, control)
    write(os.path.join(out, "xform", "xform_results.json"), json.dumps(res, indent=1))
    fm = lambda a, b: f"{a:.1f} / {b:.1f}"
    md = ["# Model assembly against transformed C (small / large)", "",
          "xC/O3: fastest C control over gcc -O3 -march=native on the reference. Per model: geomean speed of the passing "
          "cells over gcc -O3 on the reference (O3) and over the C control (xC); > 1: model faster.", "",
          "| kernel | xC/O3 | " + " | ".join(f"{n} O3 | {n} xC" for n in NAMES) + " |", "|---|---|" + "---|---|" * len(NAMES)]
    for k in X.ORDER:
        c = [fm(res["xc_o3"]["small"][k], res["xc_o3"]["large"][k])]
        for n in NAMES:
            r = res["model"][n]
            c += [fm(r["o3"]["small"][k], r["o3"]["large"][k]), fm(r["xc"]["small"][k], r["xc"]["large"][k])]
        md.append(f"| {k} | " + " | ".join(c) + " |")
    md += ["", "Geomean over the kernels of the speed over the control, with a 95% bootstrap interval over kernels:", ""]
    for n in NAMES:
        a = res["model"][n]["xc_ci"]
        md.append("- {}: small {:.2f} [{:.2f}, {:.2f}], large {:.2f} [{:.2f}, {:.2f}]".format(n, *a["small"], *a["large"]))
    write(os.path.join(out, "xform", "report.md"), "\n".join(md) + "\n")


def library(data, cells, out):
    lib = L.lib_data()
    R = {m[0]: L.ratios(data, lib, cells, m[1], m[2]) for m in FIVE}
    groups = list(L.LEVELS.items()) + [("all", L.ALL)]
    md = ["# OpenBLAS and the models against OpenBLAS", "",
          "OpenBLAS / gcc: serial OpenBLAS over gcc -O2. Model columns: model over OpenBLAS (geomean over the kernels of "
          "each BLAS level; > 1: model faster).", "",
          "| size | kernels | OpenBLAS / gcc | " + " | ".join(NAMES) + " |", "|---|---|---|" + "---|" * len(NAMES)]
    for s in t.SIZES:
        for label, ks in groups:
            vals = [L.level_geo({k: L.lib_speed(lib, k, s) for k in L.ALL}, ks)] + [L.level_geo(R[n][s], ks) for n in NAMES]
            md.append(f"| {s} | {label} ({len(ks)}) | " + " | ".join(f"{v:.2f}" for v in vals) + " |")
    nonrm = [k for k in L.ALL if k != "nrm2"]
    b1 = [k for k in L.LEVELS["BLAS-1"] if k != "nrm2"]
    for label, ks in (("BLAS-1 without nrm2", b1), ("all without nrm2", nonrm)):
        md.append(f"\n{label}: " + "; ".join(f"{s} " + " / ".join(f"{L.level_geo(R[n][s], ks):.2f}" for n in NAMES)
                                             for s in t.SIZES))
    nr = [R[n]["small"]["nrm2"] for n in NAMES]
    md.append(f"\nnrm2, small size, model / OpenBLAS: {min(nr):.1f} to {max(nr):.1f}")
    md += ["", "## Per kernel", "",
           "| kernel | OpenBLAS / gcc s | l | " + " | ".join(f"{n} s | l" for n in NAMES) + " |",
           "|---|---|---|" + "---|---|" * len(NAMES)]
    for k in L.ALL:
        vals = [L.lib_speed(lib, k, s) for s in t.SIZES] + [R[n][s][k] for n in NAMES for s in t.SIZES]
        md.append(f"| {k} | " + " | ".join(f"{x:.2f}" for x in vals) + " |")
    ov = {n: {s: bootstrap({k: [v] for k, v in R[n][s].items()}, kernel_geomean) for s in t.SIZES} for n in NAMES}
    md += ["", "## Overall, model / OpenBLAS, geomean over the 15 kernels [95% bootstrap interval over kernels]", ""]
    md += [f"- {n}: " + ", ".join(f"{s} {c[0]:.2f} [{c[1]:.2f}, {c[2]:.2f}]" for s, c in ov[n].items()) for n in NAMES]
    write(os.path.join(out, "lib", "report.md"), "\n".join(md) + "\n")
    write(os.path.join(out, "lib", "lib_results.json"), json.dumps(
        {"overall": ov, "levels": {n: {s: [L.level_geo(R[n][s], ks) for _, ks in groups] for s in t.SIZES} for n in NAMES}},
        indent=1))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--out", default=os.path.join(t.RESULTS, "analysis"))
    a = p.parse_args()
    data, cells = t.load()
    perkernel(data, cells, a.out)
    xform(data, cells, a.out)
    library(data, cells, a.out)


if __name__ == "__main__":
    main()
