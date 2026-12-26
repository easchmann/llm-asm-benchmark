import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import speed_common as t
import speed_lib as L
from desc_perf import geomean

GROUPS = [("BLAS-1 without nrm2", "axpy dot scal"), ("nrm2", "nrm2"), ("fused BLAS-2", "atax bicg gemver mvt"),
          ("other BLAS-2", "gesummv trmv"), ("BLAS-3", "2mm 3mm gemm syrk trmm"), ("all", " ".join(L.ALL)),
          ("all without nrm2", " ".join(k for k in L.ALL if k != "nrm2"))]
MODELS = [m for m in t.SPEED_VARIANTS if m[0] in ("Claude Opus 5", "Claude Opus 5.5", "Kimi-K3")]
data, cells = t.load()
lib = L.lib_data()
R = {name: L.ratios(data, lib, cells, run, model) for name, run, model in MODELS}
for s in t.SIZES:
    for g, ks in GROUPS:
        ks = ks.split()
        ob = geomean([L.lib_speed(lib, k, s) for k in ks])
        print(s, g, len(ks), f"{ob:.2f}", *(f"{L.level_geo(R[n][s], ks):.2f}" for n, *_ in MODELS), sep=" | ")
