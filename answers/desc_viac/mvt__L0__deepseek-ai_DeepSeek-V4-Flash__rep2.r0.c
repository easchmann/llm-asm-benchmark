```c
#include <math.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A) {
    // First loop: x1[i] += sum_j A[i*n + j] * y_1[j]
    for (long i = 0; i < n; i++) {
        double acc = 0.0;
        const double *row = A + i * n;
        for (long j = 0; j < n; j++) {
            acc += row[j] * y_1[j];
        }
        x1[i] += acc;
    }
    
    // Second loop: x2[i] += sum_j A[j*n + i] * y_2[j]
    for (long i = 0; i < n; i++) {
        double acc = 0.0;
        for (long j = 0; j < n; j++) {
            acc += A[j * n + i] * y_2[j];
        }
        x2[i] += acc;
    }
}
