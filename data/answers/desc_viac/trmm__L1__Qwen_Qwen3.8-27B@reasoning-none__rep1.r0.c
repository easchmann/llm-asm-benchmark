#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * A is m x m, row-major, unit lower triangular.
     * B is m x n, row-major.
     * 
     * For each row i of B (in increasing order):
     *   For each column j:
     *     B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
     * 
     * Since we process rows in increasing order, when processing row i,
     * rows k > i have not yet been modified (they will be processed later),
     * so B[k][j] holds the original value at that point.
     * 
     * Wait, let me re-read: "for each row i of B, in increasing order"
     * So i goes from 0 to m-1.
     * When we process row i, we need B[k][j] for k from i+1 to m-1.
     * Since k > i, and we process in increasing order, rows k > i have NOT
     * been updated yet, so B[k][j] still holds the input value.
     * This is correct.
     * 
     * A is stored row-major with m columns. A[k][i] is at index k*m + i.
     * B is stored row-major with n columns. B[i][j] is at index i*n + j.
     */
    
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double sum = B[i * n + j];
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
