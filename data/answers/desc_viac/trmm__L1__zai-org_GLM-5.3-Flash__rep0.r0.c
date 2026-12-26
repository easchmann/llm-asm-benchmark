#include <stddef.h>

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /* Solve for the final values of B row by row.
     * Row i's result depends on the *final* values of rows i+1..m-1,
     * so process rows from the bottom up. Row i accumulates
     * A[k][i] * B[k][j] for k = i+1..m-1 (A is unit lower triangular,
     * only strictly-lower entries are read), then the row is scaled
     * by alpha. The implicit unit diagonal needs no special handling.
     */
    for (long i = m - 1; i >= 0; i--) {
        double *restrict Bi = B + (long)i * n;

        /* Bi[j] += A[k][i] * Bk[j] for all columns j */
        for (long k = i + 1; k < m; k++) {
            double a = A[(long)k * m + i];
            const double *restrict Bk = B + (long)k * n;
            for (long j = 0; j < n; j++) {
                Bi[j] += a * Bk[j];
            }
        }

        /* Scale the completed row by alpha */
        if (alpha != 1.0) {
            for (long j = 0; j < n; j++) {
                Bi[j] *= alpha;
            }
        }
    }
}
