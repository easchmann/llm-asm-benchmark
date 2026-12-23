#include <math.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A) {
    // Add A * y_1 to x1
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        const double *row = A + i * n;
        for (long j = 0; j < n; j++) {
            sum += row[j] * y_1[j];
        }
        x1[i] += sum;
    }
    
    // Add A^T * y_2 to x2
    for (long j = 0; j < n; j++) {
        double sum = 0.0;
        for (long i = 0; i < n; i++) {
            sum += A[i * n + j] * y_2[i];
        }
        x2[j] += sum;
    }
}
