# renamed and restructured variants of six PolyBench-derived kernels (contamination check):
# new function and array names, permuted arguments, column-major storage (all but rn_jacobi1d); same mathematics
ORIGIN = {"rn_gemm": "gemm", "rn_bicg": "bicg", "rn_mvt": "mvt", "rn_gesummv": "gesummv", "rn_trmm": "trmm",
          "rn_jacobi1d": "jacobi1d"}
