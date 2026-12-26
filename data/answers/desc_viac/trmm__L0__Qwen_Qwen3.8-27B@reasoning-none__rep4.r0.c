#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double acc = B[i * n + j];
            for (long k = i + 1; k < m; k++) {
                acc += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * acc;
        }
    }
}
