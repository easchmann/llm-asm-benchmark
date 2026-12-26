/*
 * bicg : s = A^T * r  and  q = A * p
 *
 * A is an n x m matrix stored row-major:  A[i][j] == A[i*m + j].
 * s and p have m elements, q and r have n elements.
 * s and q are written only (their incoming contents are undefined).
 *
 * Semantics implemented (exactly as specified):
 *
 *   for j in [0, m):  s[j] = 0
 *   for i in [0, n):
 *       q[i] = sum_{j in [0,m)} A[i][j] * p[j]        (accumulated j = 0..m-1)
 *       for j in [0, m):  s[j] += r[i] * A[i][j]
 */

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    const double *row;   /* pointer to the current row of A, advanced by m */
    double acc;          /* running dot product for the current row        */
    double ri;           /* r[i] cached for the current row                */
    long i, j;

    /* s <- 0 */
    for (j = 0; j < m; ++j) {
        s[j] = 0.0;
    }

    row = A;

    for (i = 0; i < n; ++i) {

        /* ---- q[i] <- sum_j A[i][j] * p[j]  (strict left-to-right order) ---- */
        ri  = r[i];
        acc = 0.0;

        for (j = 0; j < m; ++j) {
            acc += row[j] * p[j];
        }
        q[i] = acc;

        /* ---- s[j] <- s[j] + r[i] * A[i][j] ---- */
        for (j = 0; j < m; ++j) {
            s[j] += ri * row[j];
        }

        row += m;   /* advance to the next row without index arithmetic */
    }
}
