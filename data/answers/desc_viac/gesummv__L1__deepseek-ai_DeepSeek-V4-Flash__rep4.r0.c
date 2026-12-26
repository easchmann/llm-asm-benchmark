#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) {
    for (long i = 0; i < n; ++i) {
        const double *rowA = A + i * n;
        const double *rowB = B + i * n;
        double accA = 0.0;
        double accB = 0.0;
        
        for (long j = 0; j < n; ++j) {
            accA += rowA[j] * x[j];
            accB += rowB[j] * x[j];
        }
        
        tmp[i] = accA;
        y[i] = alpha * accA + beta * accB;
    }
}
