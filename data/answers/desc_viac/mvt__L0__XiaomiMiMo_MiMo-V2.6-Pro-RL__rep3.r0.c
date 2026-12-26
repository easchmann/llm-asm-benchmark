/*
 * mvt.c
 *
 *   x1 := x1 + A   * y_1
 *   x2 := x2 + A^T * y_2
 *
 * A is an n x n matrix stored in row-major order, i.e. A[i*n + j] is the
 * element (i, j).  x1 and x2 are updated (their initial values are kept).
 */

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* The caller guarantees that the arrays do not overlap. */
    double       * restrict X1 = x1;
    double       * restrict X2 = x2;
    const double * restrict Y1 = y_1;
    const double * restrict Y2 = y_2;
    const double * restrict MA = A;

    long i, j, k;

    /* ------------------------------------------------------------------
     * x1 += A * y_1
     *
     * One dot product per row: A and y_1 are both walked contiguously.
     * Four partial sums break the serial dependency on the accumulation
     * (and let the compiler turn the loop into a vector reduction).
     * ------------------------------------------------------------------ */
    for (i = 0; i < n; ++i) {
        const double *a = MA + i * n;
        double s0 = X1[i];
        double s1 = 0.0, s2 = 0.0, s3 = 0.0;

        k = 0;
        for (; k + 3 < n; k += 4) {
            s0 += a[k]     * Y1[k];
            s1 += a[k + 1] * Y1[k + 1];
            s2 += a[k + 2] * Y1[k + 2];
            s3 += a[k + 3] * Y1[k + 3];
        }
        for (; k < n; ++k)
            s0 += a[k] * Y1[k];

        X1[i] = (s0 + s1) + (s2 + s3);
    }

    /* ------------------------------------------------------------------
     * x2 += A^T * y_2
     *
     * The naive form walks the columns of A, which is cache and TLB
     * hostile.  Instead the matrix is always read row-wise:
     *
     *  - rows of x2 are processed in blocks small enough to be kept in
     *    cache (for moderate n the whole of x2 fits, so the block is the
     *    entire vector),
     *  - four rows of A are folded into one sweep over a block of x2, so
     *    x2 is touched only n/4 times instead of n times.
     *
     * For every element of x2 the additions still happen in increasing
     * order of j, exactly as in the reference code.
     * ------------------------------------------------------------------ */
    {
        /* 8 * 8192 == 64 KiB: a whole x2 then stays comfortably in cache. */
        const long blk = (n <= 8192) ? n : 256;
        long i0;

        for (i0 = 0; i0 < n; i0 += blk) {
            long m = n - i0;
            double * restrict xp = X2 + i0;

            if (m > blk) m = blk;

            j = 0;
            for (; j + 3 < n; j += 4) {
                const double *a0 = MA + j * n + i0;
                const double *a1 = a0 + n;
                const double *a2 = a1 + n;
                const double *a3 = a2 + n;
                const double c0 = Y2[j], c1 = Y2[j + 1], c2 = Y2[j + 2], c3 = Y2[j + 3];

                for (k = 0; k < m; ++k) {
                    double t = xp[k];
                    t += a0[k] * c0;
                    t += a1[k] * c1;
                    t += a2[k] * c2;
                    t += a3[k] * c3;
                    xp[k] = t;
                }
            }

            /* Remaining rows of A (n % 4). */
            for (; j < n; ++j) {
                const double *a = MA + j * n + i0;
                const double c = Y2[j];

                for (k = 0; k < m; ++k)
                    xp[k] += a[k] * c;
            }
        }
    }
}
