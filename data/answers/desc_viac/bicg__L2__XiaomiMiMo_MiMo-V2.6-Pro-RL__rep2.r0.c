/*
 * bicg - BiCG transpose operation
 *
 *   s = A^T r     (s has m entries)
 *   q = A  p      (q has n entries)
 *
 * A is an n x m matrix stored row-major, i.e. A(i, j) == A[i * m + j].
 * s and q are outputs only, and none of the arrays overlap, so q[i] can be
 * filled in as soon as row i has been processed and s may simply be
 * accumulated into.
 *
 * The two results are computed together in one streaming pass over A, so
 * every element of A is read exactly once and the traversal is fully
 * sequential (ideal for the hardware prefetchers).  The accumulation order
 * is the natural one: for a fixed output element the terms are added in
 * increasing row/column index order.
 */

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    const double *row = A;
    long i, j;

    /* s is the accumulator of the vec-mat product, start it at zero. */
    for (j = 0; j < m; ++j)
        s[j] = 0.0;

    for (i = 0; i < n; ++i, row += m) {
        const double ri = r[i];
        double qi = 0.0;

        for (j = 0; j < m; ++j) {
            const double a = row[j];

            /* q[i] += a * p[j] */
            qi += a * p[j];
            /* s[j] += a * r[i] */
            s[j] += a * ri;
        }

        q[i] = qi;
    }
}
