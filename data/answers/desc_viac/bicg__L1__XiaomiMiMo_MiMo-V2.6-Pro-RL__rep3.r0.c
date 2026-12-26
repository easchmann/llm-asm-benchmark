/* bicg
 *
 * A : n x m matrix, row-major: element (i, j) is A[i*m + j]
 * s : m elements  (output, zeroed here)
 * q : n elements  (output)
 * p : m elements  (input)
 * r : n elements  (input)
 *
 *   s[j] = sum_i r[i] * A[i][j]
 *   q[i] = sum_j A[i][j] * p[j]
 *
 * The summation order is not specified by the reference definition; partial
 * sums are accumulated in several independent accumulators so that the ILP of
 * the dot product loop is not limited by a single floating point dependency
 * chain.  The final combination is a balanced tree, so the result stays well
 * within the usual rounding tolerance of the naive reduction.
 */

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    long i, j;

    /* s = 0 */
    for (j = 0; j < m; ++j)
        s[j] = 0.0;

    for (i = 0; i < n; ++i) {
        const double *Ai = A + i * m;
        const double ri = r[i];
        double acc0 = 0.0, acc1 = 0.0, acc2 = 0.0, acc3 = 0.0;

        /* q[i] = Ai . p   (four independent partial sums) */
        j = 0;
        for (; j + 4 <= m; j += 4) {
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

        /* s += r[i] * Ai   (element independent -> auto-vectorizable) */
        for (j = 0; j < m; ++j)
            s[j] += ri * Ai[j];
    }
}
