#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Process rows in increasing order as required.
    for (long i = 0; i < m; ++i) {
        // For each column j of B (all columns are independent for this row)
        for (long j = 0; j < n; ++j) {
            double sum = 0.0;
            // Sum over k > i (below diagonal) of A[k][i] * B[k][j]
            for (long k = i + 1; k < m; ++k) {
                // A is unit lower triangular, element (k, i) with k > i
                // valid index: A[k*m + i]
                sum += A[k * m + i] * B[k * n + j];
            }
            // B[i][j] = alpha * (B[i][j] + sum)
            B[i * n + j] = alpha * (B[i * n + j] + sum);
        }
    }
}
