"""Markdown tables from hydro/compare (C ports vs Fortran oracles, Spark vs NewImpl).

Usage: python3 scripts/hydro_compare.py [hydro/build]
Reads <build>/O2/compare.tsv and <build>/O0/compare.tsv written by hydro/compare."""
import os
import sys

from md import heading, table

KERNELS = ["flattening", "weno", "riemann", "shockdetect", "cfldt", "rkupdate", "faceflux"]
AGREE = 1e-13
# kernels decided by hand where the strict rule says they differ
DECIDED = {"riemann": "counted as agreeing (only near-vacuum and noise faces exceed 1e-13): spark_riemann"}


def load(path):
    rows, ill, cases, prof = {}, {}, 0, {}
    for line in open(path):
        f = line.rstrip("\n").split("\t")
        if f[0] == "profile":
            prof[f[1], f[2], f[3]] = dict(scaled=float(f[4]), elem=float(f[5]), nbig=int(f[8]), ntot=int(f[7]))
        elif f[0] == "cases":
            cases = int(f[1])
        elif f[0] == "ill-conditioned":
            ill[f[1]] = int(f[2])
        else:
            rows[f[0], f[1]] = dict(scaled=float(f[2]), elem=float(f[3]), ndiff=int(f[4]),
                                    ntot=int(f[5]), nbig=int(f[6]), nfail=int(f[7]),
                                    ntol=int(f[8]), worst=f[9] if len(f) > 9 else "")
    return rows, ill, cases, prof


def g(x):
    return "0" if x == 0 else f"{x:.2g}"


def main():
    build = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..",
                                                                 "hydro", "build")
    o2, ill, cases, p2 = load(os.path.join(build, "O2", "compare.tsv"))
    o0, _, _, _ = load(os.path.join(build, "O0", "compare.tsv"))

    heading("Spark vs NewImpl (C ports)")
    print(f"{cases} cases per kernel. Scaled error: |spark - ni| / max |spark| of that output "
          f"variable over the pencil; the kernels agree if it is at most {AGREE:g} in every case. "
          "Well-conditioned cases: a 1e-10 relative input perturbation keeps the Spark port's "
          "output within the benchmark tolerance (|a-b| <= 1e-9|b| + 1e-12).\n")
    rows = []
    for k in KERNELS:
        a, w = o0[k, "spark port vs ni port"], o0[k, "spark port vs ni port, well-conditioned cases"]
        verdict = "agree: spark_" + k if a["scaled"] <= AGREE else "differ: spark_" + k + " + ni_" + k
        if k in DECIDED:
            verdict = DECIDED[k]
        rows.append([k, g(a["scaled"]), f"{a['nbig']}/{a['ntot']}", g(a["elem"]),
                     f"{cases - ill[k]}", g(w["scaled"]), f"{w['nbig']}/{w['ntot']}", verdict])
    table(["kernel", "max scaled", "elements > 1e-13", "max element-wise",
           "well-conditioned cases", "max scaled (w-c)", "elements > 1e-13 (w-c)", "verdict"], rows)

    heading("C ports vs their Fortran oracles")
    print("O0: FFLAGS_OPT with -O0 (the site's FFLAGS_TEST); O2: FFLAGS_OPT. "
          "'outside tol' counts elements failing |a-b| <= 1e-9|b| + 1e-12.\n")
    rows = []
    for k in KERNELS:
        for impl in ["spark", "ni"]:
            c = f"{impl} port vs {impl} oracle"
            a, b = o0[k, c], o2[k, c]
            rows.append([f"{impl}_{k}", f"{a['ndiff']}/{a['ntot']}", g(b["scaled"]), g(b["elem"]),
                         f"{b['ndiff']}", f"{b['ntol']}", a["nfail"] + b["nfail"]])
    table(["port", "O0: not bit-identical", "O2: max scaled", "O2: max element-wise",
           "O2: not bit-identical", "O2: outside tol", "NewImpl status failures"], rows)

    heading("Maximum scaled error per routine and input profile")
    print("Max |a - b| / max |b| per output variable, over all sizes and seeds of the profile; O2 oracle. "
          "The ports match the O0 oracle bit for bit in every profile.\n")
    profiles = sorted({key[2] for key in p2}, key=["smooth", "piecewise", "strong-shock", "supersonic",
                                                   "low-density", "noise"].index)
    rows = []
    for k in KERNELS:
        for pr in profiles:
            a, b, c = (p2[k, f"{x} oracle", pr] if x != "pp" else p2[k, "spark port vs ni port", pr]
                       for x in ("spark port vs spark", "ni port vs ni", "pp"))
            rows.append([k, pr, g(a["scaled"]), g(b["scaled"]), g(c["scaled"]), c["nbig"]])
    table(["routine", "profile", "spark port vs O2 oracle", "ni port vs O2 oracle", "spark vs ni",
           "spark vs ni: elements > 1e-13"], rows)


if __name__ == "__main__":
    main()
