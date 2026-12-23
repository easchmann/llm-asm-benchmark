#include <math.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A) {
    // For each row i: compute sum_j A[i][j] * y_1[j] and add to x1[i]
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        const double *row = A + i * n;
        for (long j = 0; j < n; ++j) {
            sum += row[j] * y_1[j];
        }
        x1[i] += sum;
    }

    // For each column i: compute sum_j A[j][i] * y_2[j] and add to x2[i]
    // To improve cache locality we iterate over rows and accumulate into x2
    for (long j = 0; j < n; ++j) {
        const double *row = A + j * n;
        double y2_val = y_2[j];
        for (long i = 0; i < n; ++i) {
            x2[i] += row[i] * y2_val;
        }
    }
}
