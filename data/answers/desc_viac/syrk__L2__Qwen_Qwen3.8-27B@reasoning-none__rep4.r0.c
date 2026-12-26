#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; i++) {
        /* Row i of A: A[i*m + j] for j = 0..m-1 */
        for (long j = 0; j <= i; j++) {
            /* Compute dot product of row i and row j of A */
            double sum = 0.0;
            for (long k = 0; k < m; k++) {
                sum += A[i * m + k] * A[j * m + k];
            }
            C[i * n + j] = alpha * sum + beta * C[i * n + j];
        }
    }
}
