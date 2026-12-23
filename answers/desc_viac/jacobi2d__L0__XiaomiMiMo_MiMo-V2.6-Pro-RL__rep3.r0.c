/*
 * jacobi2d - 2-D Jacobi time stepping.
 *
 *   for t in [0, tsteps)
 *       B[interior] = 0.2 * (5-point stencil of A)
 *       A[interior] = 0.2 * (5-point stencil of B)
 *
 * A and B are n x n matrices in row-major order (element (i,j) lives at
 * index i*n + j).  They are both read and written, they never overlap,
 * and only interior elements (1 <= i,j <= n-2) are updated; the border
 * rows/columns are fixed boundary values and are left untouched.
 *
 * Strategy:
 *   - The two sweeps are factored into one inlined helper that takes
 *     restrict pointers, so the optimiser knows dst/src never alias and
 *     may auto-vectorise the inner loop.
 *   - All row addresses are kept in plain pointers that simply advance
 *     by n per iteration; no index multiplications occur in the inner
 *     loop and the working set per row is 3 source rows + 1 dest row,
 *     which is streamed sequentially (good for prefetchers).
 *   - The expression order matches the reference exactly
 *     (center, left, right, down, up) so results are bit-identical
 *     under IEEE rounding.
 */

static void jacobi_sweep(double * restrict dst,
                         const double * restrict src,
                         long n)
{
    const long last = n - 1;        /* exclusive bound for rows and columns */

    double       * restrict d = dst + n;          /* dst row i     */
    const double * restrict u = src;              /* src row i - 1 */
    const double * restrict c = src + n;          /* src row i     */
    const double * restrict w = src + 2 * n;      /* src row i + 1 */

    for (long i = 1; i < last; ++i) {
        for (long j = 1; j < last; ++j) {
            d[j] = 0.2 * (c[j] + c[j - 1] + c[j + 1] + w[j] + u[j]);
        }
        d += n;
        u += n;
        c += n;
        w += n;
    }
}

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    if (n < 3 || tsteps < 1) {
        return;
    }

    double * restrict a = A;
    double * restrict b = B;

    for (long t = 0; t < tsteps; ++t) {
        jacobi_sweep(b, a, n);   /* B interior := stencil(A) */
        jacobi_sweep(a, b, n);   /* A interior := stencil(B) */
    }
}
