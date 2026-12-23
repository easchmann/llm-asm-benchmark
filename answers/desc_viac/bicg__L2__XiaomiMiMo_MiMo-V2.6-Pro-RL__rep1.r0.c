/*
 * bicg:  s = A^T * r   and   q = A * p
 *
 * A is an n x m matrix in row-major order: element (i, j) is A[i*m + j].
 * s and p have m elements; q and r have n elements.
 * A, p and r are read-only inputs; s and q are initialised here.
 */

void bicg(long m, long n,
          const double *A,
          double *s,
          double *q,
          const double *p,
          const double *r)
{
    long i, j;
    const double *row;

    if (m <= 0 || n <= 0) {
        return;
    }

    /* s accumulates over all rows, so it must start at zero. */
    for (j = 0; j < m; ++j) {
        s[j] = 0.0;
    }

    /* Single row-major pass over A:
     *   s[j] += A[i][j] * r[i]      ->  s = A^T r
     *   acc  += A[i][j] * p[j]      ->  q[i] = (A p)[i]
     * Accumulations run in increasing j (and increasing i for s),
     * i.e. plain left-to-right summation.
     */
    row = A;
    for (i = 0; i < n; ++i, row += m) {
        const double ri = r[i];
        double acc = 0.0;

        for (j = 0; j < m; ++j) {
            const double a = row[j];

            s[j] += a * ri;
            acc  += a * p[j];
        }

        q[i] = acc;
    }
}
