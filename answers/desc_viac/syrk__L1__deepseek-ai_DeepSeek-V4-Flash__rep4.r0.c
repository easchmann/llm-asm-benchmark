```c
#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; ++i) {
        for (long j = 0; j <= i; ++j) {
            double sum = 0.0;
            const double *row_i = A + i * m;
            const double *row_j = A + j * m;
            for (long k = 0; k < m; ++k) {
                sum += row_i[k] * row_j[k];
            }
            C[i * n + j] = beta * C[i * n + j] + alpha * sum;
        }
    }
}
