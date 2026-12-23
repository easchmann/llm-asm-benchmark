/*
 * trmv:  y = L * x
 *
 * L is an n x n matrix stored row-major with only its lower triangle
 * (j <= i) referenced; x and y hold n elements each.  The three arrays
 * never overlap.
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    long i, j, k;

    /*
     * The rows are handled in blocks of eight.  For the block starting at
     * row i, every column j < i lies inside the lower triangle of all eight
     * rows of the block, so the contributions of those columns can be
     * accumulated with eight independent running sums: this hides the
     * adder latency while keeping the accesses to L sequential within each
     * row (perfect cache-line utilisation).
     *
     * The columns i .. i+7 form the diagonal block of the row block; for
     * row i+k only the columns <= i+k belong to the matrix, which is dealt
     * with in a short loop afterwards.
     *
     * For each row the terms are summed in increasing column order, exactly
     * as in a plain row-by-row double loop.
     */
    for (i = 0; i + 8 <= n; i += 8) {
        const double *r0 = L + i * n;
        const double *r1 = r0 + n;
        const double *r2 = r1 + n;
        const double *r3 = r2 + n;
        const double *r4 = r3 + n;
        const double *r5 = r4 + n;
        const double *r6 = r5 + n;
        const double *r7 = r6 + n;
        double a0 = 0.0, a1 = 0.0, a2 = 0.0, a3 = 0.0;
        double a4 = 0.0, a5 = 0.0, a6 = 0.0, a7 = 0.0;
        double s[8];

        /* full columns j = 0 .. i-1 */
        for (j = 0; j < i; ++j) {
            const double xj = x[j];
            a0 += r0[j] * xj;
            a1 += r1[j] * xj;
            a2 += r2[j] * xj;
            a3 += r3[j] * xj;
            a4 += r4[j] * xj;
            a5 += r5[j] * xj;
            a6 += r6[j] * xj;
            a7 += r7[j] * xj;
        }

        s[0] = a0; s[1] = a1; s[2] = a2; s[3] = a3;
        s[4] = a4; s[5] = a5; s[6] = a6; s[7] = a7;

        /* diagonal block: columns i .. i+k of row i+k */
        for (k = 0; k < 8; ++k) {
            const double *row = L + (i + k) * n;
            double t = s[k];
            for (j = i; j <= i + k; ++j)
                t += row[j] * x[j];
            y[i + k] = t;
        }
    }

    /* remaining rows (fewer than eight) */
    for (; i < n; ++i) {
        const double *row = L + i * n;
        double t = 0.0;
        for (j = 0; j <= i; ++j)
            t += row[j] * x[j];
        y[i] = t;
    }
}
