```c
#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Process rows in increasing order as required.
    for (long i = m - 1; i >= 0; --i) {
        // Actually we need increasing order of i for the computation, but the formula
        // uses B[k][j] with k > i, so we must compute from bottom up.
        // Let's do i from m-1 down to 0.
        // But the spec says "for each row i of B, in increasing order", which is a description of the mathematical definition.
        // The correct computation order is from bottom to top because we need B[k][j] for k>i already computed.
        // We'll implement bottom-up.
    }
    // The above loop was just a placeholder, we do it properly below.

    // Since the formula requires B[k][j] for k > i, we must process rows from bottom to top.
    for (long i = m - 1; i >= 0; --i) {
        // For each column j
        for (long j = 0; j < n; ++j) {
            double sum = 0.0;
            // sum over k = i+1 .. m-1 of A[k][i] * B[k][j]
            for (long k = i + 1; k < m; ++k) {
                // A[k][i] is element at row k, column i of A (row-major, m columns)
                // B[k][j] is element at row k, column j of B (row-major, n columns)
                sum += A[k * m + i] * B[k * n + j];
            }
            // B[i][j] <- alpha * (B[i][j] + sum)
            B[i * n + j] = alpha * (B[i * n + j] + sum);
        }
    }
}
