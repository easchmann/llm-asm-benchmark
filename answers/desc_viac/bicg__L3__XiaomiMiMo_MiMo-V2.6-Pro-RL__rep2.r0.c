/* bicg: s = A^T * r   and   q = A * p
 *
 * A is an n x m matrix, row-major: A[i][j] == A[i*m + j].
 * s, p : length m      q, r : length n
 * s and q are outputs only; A is read-only.
 */

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    long i, j;

    /* s accumulates over all rows, so it must start at zero. */
    for (j = 0; j < m; ++j) {
        s[j] = 0.0;
    }

    /*
     * For every row i of A, in one sweep of memory:
     *   q[i] = sum_j A[i][j] * p[j]        (sweep seen sequentially)
     *   s[j] += A[i][j] * r[i]   for all j
     * A is streamed row by row and each element is loaded only once.
     */
    for (i = 0; i < n; ++i) {
        const double *row = A + i * m;
        const double ri = r[i];
        double acc = 0.0;

        for (j = 0; j < m; ++j) {
            const double aij = row[j];
            acc += aij * p[j];
            s[j] += ri * aij;
        }

        q[i] = acc;
    }
}
