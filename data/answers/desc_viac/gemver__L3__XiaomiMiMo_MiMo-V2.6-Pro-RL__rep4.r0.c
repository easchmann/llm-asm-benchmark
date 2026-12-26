/* gemver
 *
 *   A = A + u1 * v1^T + u2 * v2^T
 *   x = x + beta * A^T * y + z        (A is the updated matrix)
 *   w = w + alpha * A * x             (A and x are the updated ones)
 *
 * A is an n x n row-major matrix (element (i,j) is A[i*n + j]); all vectors
 * have n elements. A, x and w are read and written, everything else is read
 * only, and no two arrays overlap.
 */

void gemver(long n, double alpha, double beta,
            double *A, const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x, const double *y, const double *z)
{
    long i, j;

    if (n <= 0) return;

    /* Local copies, marked restrict: the caller guarantees no aliasing. */
    double * const restrict Ap = A;
    double * const restrict xp = x;
    double * const restrict wp = w;
    const double * const restrict u1p = u1;
    const double * const restrict u2p = u2;
    const double * const restrict v1p = v1;
    const double * const restrict v2p = v2;
    const double * const restrict yp = y;
    const double * const restrict zp = z;

    /*
     * Step 1: A += u1 * v1^T + u2 * v2^T.
     *
     * Row i of A is completely final as soon as it has been rewritten, so the
     * contribution of this row to x (which is x += beta * A^T * y, using the
     * updated A) can be folded into the same loop:
     *
     *     x[j] += sum_i beta * y[i] * A[i,j]
     */
    for (i = 0; i < n; ++i) {
        double * const restrict arow = Ap + i * n;
        const double u1i = u1p[i];
        const double u2i = u2p[i];
        const double byi = beta * yp[i];

        for (j = 0; j < n; ++j) {
            const double aij = arow[j] + u1i * v1p[j] + u2i * v2p[j];
            arow[j] = aij;
            xp[j] += byi * aij;
        }
    }

    /* x += z */
    for (j = 0; j < n; ++j) {
        xp[j] += zp[j];
    }

    /*
     * Step 3: w += alpha * A * x, with the updated A and the updated x.
     * The dot product runs along a row of A, i.e. sequentially in memory.
     */
    for (i = 0; i < n; ++i) {
        const double * const restrict arow = Ap + i * n;
        double s = 0.0;

        for (j = 0; j < n; ++j) {
            s += arow[j] * xp[j];
        }

        wp[i] += alpha * s;
    }
}
