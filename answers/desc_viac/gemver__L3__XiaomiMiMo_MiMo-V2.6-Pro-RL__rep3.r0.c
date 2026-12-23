/*
 * gemver (PolyBench kernel) — plain C11 implementation.
 *
 *   A    <- A + u1*v1' + u2*v2'          (n x n, row-major)
 *   x    <- x + beta * A' * y + z
 *   w    <- w + alpha * A * x
 *
 * A, x, w are read and written; all other arguments are read-only.
 * The arrays do not overlap each other.
 */

void gemver(long n,
            double alpha,
            double beta,
            double *A,
            const double *u1,
            const double *v1,
            const double *u2,
            const double *v2,
            double *w,
            double *x,
            const double *y,
            const double *z)
{
    /* Local restrict-qualified copies let the compiler assume that the
     * arrays do not alias (which the specification guarantees), enabling
     * aggressive vectorisation.  The signature itself is unchanged. */
    double *const restrict a = A;
    double *const restrict wp = w;
    double *const restrict xp = x;
    const double *const restrict u1p = u1;
    const double *const restrict v1p = v1;
    const double *const restrict u2p = u2;
    const double *const restrict v2p = v2;
    const double *const restrict yp  = y;
    const double *const restrict zp  = z;

    long i, j;

    /* A = A + u1*v1' + u2*v2' */
    for (i = 0; i < n; ++i) {
        const double u1i = u1p[i];
        const double u2i = u2p[i];
        double *const row = a + i * n;

        for (j = 0; j < n; ++j) {
            row[j] = row[j] + u1i * v1p[j] + u2i * v2p[j];
        }
    }

    /* x = x + beta * A' * y   (A' * y computed by traversing A row-major) */
    for (i = 0; i < n; ++i) {
        const double yi = yp[i];
        const double *const row = a + i * n;

        for (j = 0; j < n; ++j) {
            xp[j] = xp[j] + beta * row[j] * yi;
        }
    }

    /* x = x + z */
    for (i = 0; i < n; ++i) {
        xp[i] = xp[i] + zp[i];
    }

    /* w = w + alpha * A * x */
    for (i = 0; i < n; ++i) {
        const double *const row = a + i * n;
        double acc = wp[i];

        for (j = 0; j < n; ++j) {
            acc += alpha * row[j] * xp[j];
        }
        wp[i] = acc;
    }
}
