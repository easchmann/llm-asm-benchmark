/* call-id: 661289 */
#include <stddef.h>

/*
 * axpy: y[i] = a * x[i] + y[i], for i in [0, n)
 *
 * Written in plain C11 for x86-64 Linux with gcc.
 *
 * Notes for good code generation without any intrinsics/inline asm:
 *   - The `restrict` qualifiers promise that x and y do not alias, so the
 *     compiler is free to vectorize this loop and hoist the loads of x
 *     without worrying about a*x[i]+y[i] writing back into x.
 *   - The accumulate style "y[i] += a * x[i]" keeps the strict IEEE
 *     double-precision rounding semantics of the reference formula
 *     (one multiply, one add per element).
 *   - No FMA contraction concerns for correctness: gcc may fuse a*x[i]+y[i]
 *     into an FMA under -ffp-contract=fast, which still computes
 *     y[i] = round(a*x[i] + y[i]) with a single rounding, a valid
 *     (and typically more accurate) evaluation of the same expression.
 *   - Reading a[i items in forward order streams x and y with unit stride,
 *     which auto-vectorizes cleanly under -O2/-O3.
 */
void axpy(long n, double a, const double *x, double *y)
{
    /* n >= 1 per the contract, but guard anyway so the function is total. */
    if (n <= 0) {
        return;
    }

    const double * restrict xr = x;
    double * restrict yr = y;

    for (long i = 0; i < n; i++) {
        yr[i] = a * xr[i] + yr[i];
    }
}
