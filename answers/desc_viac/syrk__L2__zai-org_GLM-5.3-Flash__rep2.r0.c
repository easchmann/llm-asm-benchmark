#include <math.h>

/*
 * syrk: C = alpha * A * A^T + beta * C, restricted to the lower triangle
 * (including the diagonal) of the n x n row-major matrix C.
 *
 * A is n x m, row-major. Only entries C[i][j] with j <= i are written;
 * entries above the diagonal are left completely untouched.
 */
void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; ++i) {
        const double *Ai = A + i * m;   /* row i of A */
        double *Ci = C + i * n;         /* row i of C */

        /* Only columns j <= i of C are updated */
        for (long j = 0; j <= i; ++j) {
            const double *Aj = A + j * m;   /* row j of A */

            /* Dot product of row i and row j of A.
             * Four independent accumulators reduce the floating-point
             * dependency chain and give the compiler more ILP. */
            double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
            long k = 0;
            const long m4 = m & ~3L;

            for (; k < m4; k += 4) {
                s0 += Ai[k + 0] * Aj[k + 0];
                s1 += Ai[k + 1] * Aj[k + 1];
                s2 += Ai[k + 2] * Aj[k + 2];
                s3 += Ai[k + 3] * Aj[k + 3];
            }
            double s = (s0 + s1) + (s2 + s3);

            /* remainder */
            for (; k < m; ++k)
                s += Ai[k] * Aj[k];

            s *= alpha;

            /* beta == 0.0 means C is not read (BLAS-style convention),
             * which also keeps the update exact if C contains
             * non-finite values and beta is 0. */
            if (beta == 0.0) {
                Ci[j] = s;
            } else {
                Ci[j] = s + beta * Ci[j];
            }
        }
    }
}
