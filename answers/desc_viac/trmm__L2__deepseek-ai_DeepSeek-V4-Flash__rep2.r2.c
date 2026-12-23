#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    for (long j = 0; j < n; j++) {
        for (long i = m-1; i >= 0; i--) {
            double sum = 0.0;
            for (long k = i+1; k < m; k++) {
                // A[k][i] * B[k][j]
                sum += A[k*m + i] * B[k*n + j];
            }
            B[i*n + j] = alpha * (B[i*n + j] + sum);
        }
    }
}
