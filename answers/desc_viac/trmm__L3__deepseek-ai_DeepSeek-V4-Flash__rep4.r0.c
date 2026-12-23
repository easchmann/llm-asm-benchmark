#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Compute B = alpha * A^T * B
    // A is m x m unit lower triangular (diagonal = 1, only below-diag stored/used)
    // B is m x n, row-major
    
    // Since A is unit lower triangular, A^T is unit upper triangular.
    // We can compute the product directly without explicitly forming A^T.
    // B_new[i][j] = alpha * sum_{k=0}^{m-1} A^T[i][k] * B[k][j]
    //             = alpha * (B[i][j] + sum_{k=0}^{i-1} A[k][i] * B[k][j])
    // because A^T[i][k] = A[k][i], and A[k][i]=0 for k>i (since lower), A[i][i]=1.
    
    for (long i = 0; i < m; ++i) {
        for (long j = 0; j < n; ++j) {
            double sum = B[i * n + j]; // diagonal term: k=i, A[i][i]=1
            // sum over k < i: A[k][i] * B[k][j]
            for (long k = 0; k < i; ++k) {
                // A[k][i] is below diagonal? In row-major, A is m x m.
                // element (k,i) of A is at index k*m + i
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
