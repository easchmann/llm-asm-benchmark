/* bicg.c
 *
 * Computes, for an n x m row-major matrix A:
 *     s = A^T * r      (s, r of length m, n respectively; s has m entries)
 *     q = A  * p
 *
 * Memory layout: A[i*m + j] is the element at row i, column j.
 * s and p contain m elements, q and r contain n elements.
 */

void bicg(long m, long n, const double *A,
          double *s, double *q,
          const double *p, const double *r)
{
    long i, j;

    /* s accumulates over rows, so initialise it to zero. */
    for (j = 0; j < m; ++j) {
        s[j] = 0.0;
    }

    /* Single pass over the rows of A: each element a_ij is used both
       for the j-th component of A^T*r (contributing to s[j]) and for
       the i-th component of A*p (accumulated locally in acc).        */
    for (i = 0; i < n; ++i) {
        const double *Ai = A + i * m;
        double ri = r[i];
        double acc = 0.0;

        for (j = 0; j < m; ++j) {
            double aij = Ai[j];
            s[j] += aij * ri;
            acc += aij * p[j];
        }

        q[i] = acc;
    }
}
