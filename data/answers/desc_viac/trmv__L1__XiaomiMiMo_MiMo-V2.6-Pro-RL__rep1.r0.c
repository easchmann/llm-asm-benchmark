/*
 * trmv -- y := L * x for a lower-triangular L stored row-major.
 *
 *   L(i, j) lives at L[i*n + j]; only the entries with j <= i are part of
 *   the matrix, the entries above the diagonal are never read.
 *
 *   y[i] = sum_{j=0}^{i} L(i, j) * x[j]
 *
 *   L, x and y do not overlap; y is written only (its previous contents
 *   are irrelevant).  Those facts are spelled out as alias information
 *   below, which is what lets the compiler schedule/vectorize the dot
 *   products.
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    if (n <= 0) {
        return;
    }

    for (long i = 0; i < n; ++i) {
        const double *restrict row = L;   /* &L(i, 0) */
        const double *restrict xp  = x;   /* &x[0]    */
        const long m = i + 1;             /* terms j = 0 .. i     */
        long j;

        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;

        /*
         * Main loop over the full row prefix, 4 terms per iteration,
         * four independent accumulation chains: they hide the latency
         * of the multiply-adds and give the compiler a reduction it can
         * turn into vector code.
         */
        for (j = 0; j + 4 <= m; j += 4) {
            s0 += row[j + 0] * xp[j + 0];
            s1 += row[j + 1] * xp[j + 1];
            s2 += row[j + 2] * xp[j + 2];
            s3 += row[j + 3] * xp[j + 3];
        }

        /* Combine the partial sums, then finish the last 0..3 terms. */
        {
            double s = (s0 + s1) + (s2 + s3);

            for (; j < m; ++j) {
                s += row[j] * xp[j];
            }

            y[i] = s;
        }

        L += n;      /* advance to the next row: more terms used next time */
    }
}
