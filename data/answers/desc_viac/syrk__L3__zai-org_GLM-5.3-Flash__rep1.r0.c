#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    /* C (n x n), A (n x m), row-major.
     * For the lower triangle (j <= i):
     *   C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
     * Elements with j > i are left untouched. */

    const long Am = m; /* row stride of A */
    const long Cn = n; /* row stride of C */

    for (long i = 0; i < n; ++i) {
        const double *Ai = A + i * Am;

        /* First update the beta-scaled existing value plus the
         * accumulated dot product for the diagonal element. */
        for (long j = 0; j <= i; ++j) {
            const double *Aj = A + j * Am;
            double s = 0.0;
            for (long k = 0; k < m; ++k) {
                s += Ai[k] * Aj[k];
            }
            C[i * Cn + j] = beta * C[i * Cn + j] + alpha * s;
        }
    }
}
