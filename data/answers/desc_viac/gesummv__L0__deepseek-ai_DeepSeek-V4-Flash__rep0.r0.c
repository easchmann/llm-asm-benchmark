#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) {
    for (long i = 0; i < n; i++) {
        double sumA = 0.0;
        double sumB = 0.0;
        const double* rowA = A + i * n;
        const double* rowB = B + i * n;
        
        for (long j = 0; j < n; j++) {
            sumA += rowA[j] * x[j];
            sumB += rowB[j] * x[j];
        }
        
        tmp[i] = sumA;
        y[i] = alpha * sumA + beta * sumB;
    }
}
