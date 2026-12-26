#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    for (long j = 0; j < n; j++) {
        // Process column j from bottom to top so that B[k][j] for k>i
        // have already been overwritten with their final values.
        for (long i = m-1; i >= 0; i--) {
            double sum = 0.0;
            // A^T B: sum over k>i of A[k][i] * B[k][j]
            // Note: A[k*m + i] is A(k,i) in row-major, with i being column index.
            for (long k = i+1; k < m; k++) {
                sum += A[k*m + i] * B[k*n + j];
            }
            // B[i][j] = alpha * (B[i][j] + sum)
            // Here B[i*n + j] still contains the original B[i][j] (upper part)
            // because we process from bottom up.
            B[i*n + j] = alpha * (B[i*n + j] + sum);
        }
    }
}
