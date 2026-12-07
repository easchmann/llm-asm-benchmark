import os
import sys

import tables_common as t
from desc_perf import Data, bootstrap, geomean, kernel_geomean

LEVELS = t.BLAS
ALL = [k for ks in LEVELS.values() for k in ks]


def lib_data():
    return Data(t.LIB, "med")


def lib_speed(lib, k, s):
    return lib.ref(k, s) / lib.base[k, "openblas", s]


def ratios(data, lib, cells, run, model):
    cs = t.select(cells, run, model)
    out = {}
    for s in t.SIZES:
        pk = t.per_kernel(cs, s)
        out[s] = {k: pk[k] / lib_speed(lib, k, s) for k in ALL if k in pk}
    return out


def level_geo(vals, kernels):
    xs = [vals[k] for k in kernels if k in vals]
    return geomean(xs) if xs else float("nan")


def overall_ci(vals):
    return bootstrap({k: [v] for k, v in vals.items()}, kernel_geomean)
