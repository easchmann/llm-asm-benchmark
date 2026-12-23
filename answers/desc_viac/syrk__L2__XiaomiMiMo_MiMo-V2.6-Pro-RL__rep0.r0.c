/*
 * syrk:  C := alpha * A * A^T + beta * C    (lower triangle of C only)
 *
 * C : n x n matrix, A : n x m matrix, both row-major.
 * Only entries C[i*n + j] with j <= i are read and written;
 * everything strictly above the diagonal is left untouched.
 */

/* Inner product of two rows of A.  Several accumulators are used so that
 * several independent flops can be in flight at once (and gcc can then
 * turn the loop into straight-line code / SIMD if it wants to).
 */
static double row_dot(const double *x, const double *y, long k)
{
    long p = 0;
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;

    for (; p + 3 < k; p += 4) {
        s0 += x[p]     * y[p];
        s1 += x[p + 1] * y[p + 1];
        s2 += x[p + 2] * y[p + 2];
        s3 += x[p + 3] * y[p + 3];
    }

    double s = (s0 + s1) + (s2 + s3);
    for (; p < k; ++p)
        s += x[p] * y[p];

    return s;
}

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    /* alpha == 0  =>  C := beta * C */
    if (alpha == 0.0) {
        for (long i = 0; i < n; ++i) {
            double *ci = C + i * n;
            for (long j = 0; j <= i; ++j)
                ci[j] = beta * ci[j];
        }
        return;
    }

    /* Row blocking: a pair of row tiles holds 2*T rows of m doubles of A,
     * which should stay resident in cache while the block is processed.
     * Target about 128 KB of working set for A.
     */
    long T = 8192 / m;
    if (T > 64) T = 64;
    if (T <  2) T = 2;

    for (long jj = 0; jj < n; jj += T) {
        long jmax = jj + T;
        if (jmax > n) jmax = n;

        for (long ii = jj; ii < n; ii += T) {
            long imax = ii + T;
            if (imax > n) imax = n;

            for (long i = ii; i < imax; ++i) {
                const double *ai = A + i * m;
                double *ci = C + i * n;

                /* only j <= i is updated (lower triangle, diagonal included) */
                long jtop = i + 1;
                if (jtop > jmax) jtop = jmax;

                for (long j = jj; j < jtop; ++j) {
                    const double *aj = A + j * m;
                    ci[j] = beta * ci[j] + alpha * row_dot(ai, aj, m);
                }
            }
        }
    }
}
