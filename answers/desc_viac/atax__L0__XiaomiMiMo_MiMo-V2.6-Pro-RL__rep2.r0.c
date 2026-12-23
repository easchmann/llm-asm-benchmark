/* ataX:  y = A^T * (A * x)
 *
 * A is m x n, row-major (element (i,j) is A[i*n + j]).
 * x, y have n elements; tmp has m elements (scratch).
 * The result is bit-identical to the reference loops: the accumulation
 * over j is performed strictly in increasing order of j, and the
 * accumulation over i is performed strictly in increasing order of i.
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* The specification guarantees the four arrays do not overlap, so we
     * may talk to the optimizer through local restrict-qualified copies
     * while keeping the function signature exactly as required. */
    const double * restrict a   = A;
    const double * restrict xv  = x;
    double       * restrict yv  = y;
    double       * restrict tv  = tmp;

    long i, j;

    /* y = 0 */
    for (j = 0; j < n; ++j) {
        yv[j] = 0.0;
    }

    for (i = 0; i < m; ++i) {
        const double * restrict row = a + i * n;
        double s = 0.0;

        /* tmp[i] = row_i . x */
        for (j = 0; j < n; ++j) {
            s += row[j] * xv[j];
        }
        tv[i] = s;

        /* y += row_i * tmp[i] */
        for (j = 0; j < n; ++j) {
            yv[j] += row[j] * s;
        }
    }
}
