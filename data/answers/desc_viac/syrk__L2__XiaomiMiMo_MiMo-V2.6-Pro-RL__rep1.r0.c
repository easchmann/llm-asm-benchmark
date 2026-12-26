/*
 * syrk -- symmetric rank-k update (lower triangle only)
 *
 *     C := alpha * A * A^T + beta * C
 *
 * Row-major storage ("i * cols + j"):
 *     C : n x n      element (i, j) at C[i*n + j]
 *     A : n x m      element (i, k) at A[i*m + k]
 *
 * Only the lower triangle of C, i.e. the entries with j <= i, is updated;
 * entries above the diagonal are left untouched.  C and A do not overlap.
 */

void syrk(long n, long m, double alpha, double beta,
          double *restrict C, const double *restrict A)
{
    /* Row blocking: keeps a tile of rows of A and C cache resident.        */
    const long NB = 64;

    long i, j, k, ib, jb;

    if (n <= 0) return;

    /* ---- C <- beta * C on the lower triangle only. ------------------- */
    /* beta == 0 replaces the old entries (rather than multiplying them), */
    /* so stale/NaN data in C cannot contaminate the result.              */
    if (beta == 0.0) {
        for (i = 0; i < n; ++i) {
            double *ci = C + i * n;
            for (j = 0; j <= i; ++j) ci[j] = 0.0;
        }
    } else if (beta != 1.0) {
        for (i = 0; i < n; ++i) {
            double *ci = C + i * n;
            for (j = 0; j <= i; ++j) ci[j] *= beta;
        }
    }

    /* alpha == 0 leaves only the beta * C part, which is already applied. */
    if (alpha == 0.0) return;

    /* ---- C <- C + alpha * A * A^T on the lower triangle. ------------- */
    for (ib = 0; ib < n; ib += NB) {
        long iend = ib + NB;
        if (iend > n) iend = n;

        for (jb = 0; jb < iend; jb += NB) {
            long jend = jb + NB;
            if (jend > iend) jend = iend;

            for (i = ib; i < iend; ++i) {
                const double *ai = A + i * m;
                double *ci = C + i * n;
                long jtop = jend;
                if (jtop > i + 1) jtop = i + 1;   /* enforce j <= i */

                for (j = jb; j < jtop; ++j) {
                    const double *aj = A + j * m;
                    double s = 0.0;

                    /* dot product of row i and row j of A, k in order     */
                    for (k = 0; k + 3 < m; k += 4) {
                        s += ai[k]     * aj[k];
                        s += ai[k + 1] * aj[k + 1];
                        s += ai[k + 2] * aj[k + 2];
                        s += ai[k + 3] * aj[k + 3];
                    }
                    for (; k < m; ++k) s += ai[k] * aj[k];

                    ci[j] += alpha * s;
                }
            }
        }
    }
}
