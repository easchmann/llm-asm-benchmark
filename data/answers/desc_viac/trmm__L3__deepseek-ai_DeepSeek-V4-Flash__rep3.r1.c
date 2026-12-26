#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // For each column of B, compute the result using original B values.
    for (long j = 0; j < n; j++) {
        // Save original column values in a temporary array.
        double temp[m];
        for (long i = 0; i < m; i++) {
            temp[i] = B[i * n + j];
        }
        // Compute new values: B(i,j) = alpha * (temp[i] + sum_{k>i} A(k,i)*temp[k])
        // A is lower triangular: A(k,i) = 0 for k < i, diagonal = 1.
        for (long i = 0; i < m; i++) {
            double sum = 0.0;
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * temp[k];
            }
            B[i * n + j] = alpha * (temp[i] + sum);
        }
    }
}
