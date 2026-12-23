/* bicg:  s = A^T * r    and    q = A * p
 *
 * A is an n x m matrix stored row-major, i.e. element (i, j) is A[i*m + j].
 * s and p have m elements, q and r have n elements.
 * s and q are output only (their incoming contents are ignored).
 */

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    long i, j;

    /* s is output only, so it must be cleared before accumulating into it. */
    for (j = 0; j < m; ++j)
        s[j] = 0.0;

    for (i = 0; i < n; ++i) {
        const double *Ai = A + i * m;   /* i-th row of A */
        const double ri  = r[i];

        /* s += r[i] * A[i, :]  -- contiguous accesses over the row */
        for (j = 0; j < m; ++j)
            s[j] += Ai[j] * ri;

        /* q[i] = A[i, :] . p  -- reduction over the row, manually unrolled
         * so the compiler can keep several independent accumulators. */
        double acc0 = 0.0, acc1 = 0.0, acc2 = 0.0, acc3 = 0.0;

        for (j = 0; j + 3 < m; j += 4) {
            const double a0 = Ai[j];
            const double a1 = Ai[j + 1];
            const double a2 = Ai[j + 2];
            const double a3 = Ai[j + 3];

            acc0 += a0 * p[j];
            acc1 += a1 * p[j + 1];
            acc2 += a2 * p[j + 2];
            acc3 += a3 * p[j + 3];
        }
        for (; j < m; ++j)
            acc0 += Ai[j] * p[j];

        q[i] = (acc0 + acc1) + (acc2 + acc3);
    }
}
