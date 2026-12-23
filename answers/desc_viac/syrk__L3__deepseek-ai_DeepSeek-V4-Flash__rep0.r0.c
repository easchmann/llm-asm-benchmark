#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; ++i) {
        for (long j = 0; j <= i; ++j) {
            double sum = 0.0;
            for (long k = 0; k < m; ++k) {
                sum += A[i * m + k] * A[j * m + k];
            }
            double c_val = C[i * n + j];
            C[i * n + j] = alpha * sum + beta * c_val;
        }
    }
}
