/* gemver
 *
 *   A[i][j] <- A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 *   x[i]    <- x[i]    + beta * sum_j A[j][i]*y[j]
 *   x[i]    <- x[i]    + z[i]
 *   w[i]    <- w[i]    + alpha * sum_j A[i][j]*x[j]
 *
 * A is n x n, row-major (element (i,j) is A[i*n + j]); the vectors have n
 * elements.  A, x and w are read/updated in place, the others are read-only,
 * and no two arrays overlap.
 */

#define GEMVER_COL_TILE 64

void gemver(long n, double alpha, double beta, double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z)
{
    double * const restrict Ap  = A;
    const double * const restrict u1p = u1;
    const double * const restrict v1p = v1;
    const double * const restrict u2p = u2;
    const double * const restrict v2p = v2;
    double * const restrict xp  = x;
    double * const restrict wp  = w;
    const double * const restrict yp  = y;
    const double * const restrict zp  = z;

    long i, j, k;

    /* 1) A[i][j] <- A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
     *    Row of A contiguous, v1/v2 contiguous; u1[i], u2[i] hoisted.      */
    for (i = 0; i < n; ++i) {
        double * const arow = Ap + i * n;
        const double s1 = u1p[i];
        const double s2 = u2p[i];

        for (j = 0; j < n; ++j) {
            arow[j] = arow[j] + s1 * v1p[j] + s2 * v2p[j];
        }
    }

    /* 2) x[i] <- x[i] + beta * sum_j A[j][i]*y[j]
     *
     * A is row-major, so touching a single column would stride by n; instead
     * the columns of x are processed in tiles and the rows of A are walked
     * contiguously.  For each i the products are still accumulated in the
     * order j = 0 .. n-1, exactly as the formula states.                   */
    for (i = 0; i < n; i += GEMVER_COL_TILE) {
        double acc[GEMVER_COL_TILE];
        long lim = n - i;

        if (lim > GEMVER_COL_TILE) {
            lim = GEMVER_COL_TILE;
        }

        for (k = 0; k < lim; ++k) {
            acc[k] = 0.0;
        }

        for (j = 0; j < n; ++j) {
            const double * const arow = Ap + j * n + i;
            const double yj = yp[j];

            for (k = 0; k < lim; ++k) {
                acc[k] = acc[k] + arow[k] * yj;
            }
        }

        for (k = 0; k < lim; ++k) {
            xp[i + k] = xp[i + k] + beta * acc[k];
        }
    }

    /* 3) x[i] <- x[i] + z[i] */
    for (i = 0; i < n; ++i) {
        xp[i] = xp[i] + zp[i];
    }

    /* 4) w[i] <- w[i] + alpha * sum_j A[i][j]*x[j]
     *    Row of A and x both contiguous.                                    */
    for (i = 0; i < n; ++i) {
        const double * const arow = Ap + i * n;
        double sum = 0.0;

        for (j = 0; j < n; ++j) {
            sum = sum + arow[j] * xp[j];
        }

        wp[i] = wp[i] + alpha * sum;
    }
}
