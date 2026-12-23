#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) {
    for (long i = 0; i < n; i++) {
        double tmp_i = 0.0;
        double y_i = 0.0;
        const double *A_row = A + i * n;
        const double *B_row = B + i * n;
        
        for (long j = 0; j < n; j++) {
            double xj = x[j];
            tmp_i += A_row[j] * xj;
            y_i += B_row[j] * xj;
        }
        
        tmp[i] = tmp_i;
        y[i] = alpha * tmp_i + beta * y_i;
    }
}
