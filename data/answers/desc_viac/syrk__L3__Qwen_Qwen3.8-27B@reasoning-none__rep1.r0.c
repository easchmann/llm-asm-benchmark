#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    /*
     * Compute C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
     * for j <= i (lower triangle including diagonal).
     *
     * A is n x m, row-major: A[i][k] = A[i*m + k]
     * C is n x n, row-major: C[i][j] = C[i*n + j]
     */
    
    for (long i = 0; i < n; i++) {
        for (long j = 0; j <= i; j++) {
            double sum = 0.0;
            for (long k = 0; k < m; k++) {
                sum += A[i * m + k] * A[j * m + k];
            }
            C[i * n + j] = beta * C[i * n + j] + alpha * sum;
        }
    }
}
