#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    double temp[m];
    
    for (long j = 0; j < n; j++) {
        for (long i = 0; i < m; i++) {
            temp[i] = B[i * n + j];
        }
        for (long i = 0; i < m; i++) {
            double sum = 0.0;
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * temp[k];
            }
            B[i * n + j] = alpha * (temp[i] + sum);
        }
    }
}
