#!/usr/bin/env python3
"""Write ref.c, L0.txt, hand.S and mutants/*.S of the numerical-library kernels from numlib/ports,
the same way as hydro/make_kernels.py (which does the work).
usage: python3 numlib/make_kernels.py [kernel ...]"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "hydro"))
from make_kernels import make  # noqa: E402

# kernel: [(mutant name, text in the port, replacement)]: typical mistakes of each algorithm
MUTANTS = {
    "fft": [
        ("no_bit_reversal", "r |= ((i >> b) & 1) << (bits - 1 - b);", "r |= ((i >> b) & 1) << b;"),
        ("twiddle_without_stride", "double wr = tw[2 * j * step], wi = tw[2 * j * step + 1];",
         "double wr = tw[2 * j], wi = tw[2 * j + 1];"),
        ("conjugate_twiddle", "double tr = wr * b[0] - wi * b[1], ti = wr * b[1] + wi * b[0];",
         "double tr = wr * b[0] + wi * b[1], ti = wr * b[1] - wi * b[0];"),
        ("last_stage_missing", "for (long len = 2; len <= n; len *= 2)", "for (long len = 2; len < n; len *= 2)"),
        ("butterfly_sign", "a[0] = a[0] + tr;", "a[0] = a[0] - tr;"),
    ],
    "cholesky": [
        ("missing_sqrt", "        d = sqrt(d);\n", ""),
        ("zeroes_upper_triangle", "A[i * n + j] = s / d;", "A[i * n + j] = s / d;\n            A[j * n + i] = 0.0;"),
        ("short_inner_product", "for (long k = 0; k < j; k++)\n                s -=",
         "for (long k = 0; k < j - 1; k++)\n                s -="),
        ("accepts_zero_pivot", "if (!(d > 0.0))", "if (d < 0.0)"),
        ("zero_based_failure", "return j + 1;", "return j;"),
    ],
    "lu": [
        ("signed_pivot_search", "if (fabs(A[i * n + k]) > fabs(A[p * n + k]))", "if (A[i * n + k] > A[p * n + k])"),
        ("last_row_on_ties", "if (fabs(A[i * n + k]) > fabs(A[p * n + k]))", "if (fabs(A[i * n + k]) >= fabs(A[p * n + k]))"),
        ("swap_from_diagonal_only", "for (long j = 0; j < n; j++) {", "for (long j = k; j < n; j++) {"),
        ("one_based_ipiv", "ipiv[k] = p;", "ipiv[k] = p + 1;"),
        ("stops_at_zero_pivot", "} else if (!info)\n            info = k + 1;", "} else\n            return k + 1;"),
    ],
    "cg": [
        ("residual_sign", "r[i] = b[i] - q[i];", "r[i] = q[i] - b[i];"),
        ("wraps_in_k", "if (k < nz - 1)\n                    s -= u[c + 1];", "if (c + 1 < nx * ny * nz)\n                    s -= u[c + 1];"),
        ("beta_inverted", "double beta = rr_new / rr;", "double beta = rr / rr_new;"),
        ("stale_rr", "        rr = rr_new;\n", ""),
        ("two_dimensional_diagonal", "double s = 6.0 * u[c];", "double s = 4.0 * u[c];"),
        ("one_iteration_too_many", "for (long it = 0; it < iters; it++)", "for (long it = 0; it <= iters; it++)"),
    ],
}

# kernels whose first argument is not a pointer: the register of their first input array, for the
# "modifies_input" mutant that make() writes when hand.S uses every callee-saved register
FIRST_ARRAY = {"cg": "r8"}

if __name__ == "__main__":
    for kernel in sys.argv[1:] or MUTANTS:
        make(kernel, os.path.join(HERE, "ports"), MUTANTS)
        path = os.path.join(HERE, "..", "kernels", "desc", kernel, "mutants", "modifies_input.S")
        if kernel in FIRST_ARRAY and os.path.exists(path):
            asm = open(path).read()
            assert asm.count("\tmovq\t$0, (%rsi)\n") == 1
            open(path, "w").write(asm.replace("\tmovq\t$0, (%rsi)\n", f"\tmovq\t$0, (%{FIRST_ARRAY[kernel]})\n"))
