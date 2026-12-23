#include <math.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A) {
    // Compute x1 = x1 + A * y_1
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[i * n + j] * y_1[j];
        }
        x1[i] += sum;
    }

    // Compute x2 = x2 + A^T * y_2
    // A^T is the transpose: (A^T)[i][j] = A[j][i]
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[j * n + i] * y_2[j];
        }
        x2[i] += sum;
    }
}
