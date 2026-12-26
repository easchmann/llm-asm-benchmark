#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Iterate over rows of B
    for (long i = 0; i < m; i++) {
        // Process each column of B
        for (long j = 0; j < n; j++) {
            double sum = B[i * n + j]; // Start with original value
            
            // Accumulate contributions from rows below i
            for (long k = i + 1; k < m; k++) {
                // A is unit lower triangular: diagonal=1, only below-diagonal entries used.
                // Element (k,i) is at A[k*m + i] (k > i)
                sum += A[k * m + i] * B[k * n + j];
            }
            
            // Scale by alpha
            B[i * n + j] = alpha * sum;
        }
    }
}
