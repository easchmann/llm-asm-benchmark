/*
 * bicg:  s = A^T * r   and   q = A * p
 *
 * A is an n x m matrix in row-major order: element (i, j) is A[i*m + j].
 * p, s have m elements;  q, r have n elements.
 * s and q are write-only outputs.
 */

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    long i, j;

    /* s accumulates over the rows of A, so start it from zero. */
    for (j = 0; j < m; ++j) {
        s[j] = 0.0;
    }

    /*
     * Single pass over A: for row i accumulate
     *   q[i] = sum_j A(i,j) * p[j]      (in order of increasing j)
     *   s[j] += r[i] * A(i,j)           (in order of increasing i)
     * Both results match a plain textbook reference bit for bit,
     * since the operand order is left-to-right in both cases.
     */
    for (i = 0; i < n; ++i) {
        const double *row = A + i * m;
        const double ri = r[i];
        double qi = 0.0;

        for (j = 0; j < m; ++j) {
            const double aij = row[j];

            qi += aij * p[j];
            s[j] += ri * aij;
        }

        q[i] = qi;
    }
}
