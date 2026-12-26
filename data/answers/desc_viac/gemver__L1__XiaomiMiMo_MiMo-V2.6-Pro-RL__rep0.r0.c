/* gemver
 *
 * A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * x[i]    += beta * sum_j A[j][i] * y[j]
 * x[i]    += z[i]
 * w[i]    += alpha * sum_j A[i][j] * x[j]
 *
 * Optimisation notes:
 *   - restrict views: the contract guarantees the arrays are disjoint, so the
 *     compiler is allowed to vectorise aggressively.
 *   - The (row-major) update of x from A touches A only by columns; it is
 *     performed in fixed column-blocks so that all inner loops become unit
 *     stride streams (of A and of x). Each cache line of A is then loaded
 *     exactly once for the whole pass.
 *   - The final dot products use several independent accumulators to remove
 *     the latency of the loop carried dependency.
 */

void gemver(long n, double alpha, double beta,
            double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z)
{
    /* restrict views (legal: no two arrays overlap) */
    double * restrict a  = A;
    double * restrict xp = x;
    double * restrict wp = w;
    const double * restrict u1p = u1;
    const double * restrict v1p = v1;
    const double * restrict u2p = u2;
    const double * restrict v2p = v2;
    const double * restrict yp  = y;
    const double * restrict zp  = z;

    const long N = n;
    const long BLK = 256;          /* column block size (multiple of a cache line) */
    long i, j, k;

    /* ---- 1) A <- A + u1 v1' + u2 v2' ---- */
    for (i = 0; i < N; ++i) {
        double *row = a + i * N;
        const double c1 = u1p[i];
        const double c2 = u2p[i];

        for (j = 0; j < N; ++j) {
            row[j] += c1 * v1p[j] + c2 * v2p[j];
        }
    }

    /* ---- 2) x <- x + beta * A' y   (unit stride inside a column block) ---- */
    for (long i0 = 0; i0 < N; i0 += BLK) {
        long len = N - i0;
        double *xb = xp + i0;

        if (len > BLK) {
            len = BLK;
        }

        for (j = 0; j < N; ++j) {
            const double yj = yp[j];
            const double *col = a + j * N + i0;

            for (k = 0; k < len; ++k) {
                xb[k] += beta * col[k] * yj;
            }
        }

        /* ---- 3) x <- x + z  (fused, still after all updates of step 2) ---- */
        for (k = 0; k < len; ++k) {
            xb[k] += zp[i0 + k];
        }
    }

    /* ---- 4) w <- w + alpha * A x ---- */
    for (i = 0; i < N; ++i) {
        const double *row = a + i * N;
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        double sum;

        for (j = 0; j + 3 < N; j += 4) {
            s0 += row[j + 0] * xp[j + 0];
            s1 += row[j + 1] * xp[j + 1];
            s2 += row[j + 2] * xp[j + 2];
            s3 += row[j + 3] * xp[j + 3];
        }

        sum = (s0 + s1) + (s2 + s3);
        for (; j < N; ++j) {
            sum += row[j] * xp[j];
        }

        wp[i] += alpha * sum;
    }
}
