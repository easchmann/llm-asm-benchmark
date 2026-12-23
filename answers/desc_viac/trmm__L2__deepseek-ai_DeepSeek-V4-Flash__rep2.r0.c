```c
#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Since A is unit lower triangular and we compute B = alpha * A^T * B,
    // we can compute this as: for each column j of B, 
    // result[i] = alpha * (B[i][j] + sum_{k > i} A[k][i] * B[k][j])
    // because A^T has rows equal to columns of A (unit upper in transpose),
    // and diagonal of A^T is 1, so B[i][j] contribution is B[i][j] itself.
    
    for (long j = 0; j < n; j++) {
        // Process each column independently
        // We compute from bottom up: for i from m-1 down to 0,
        // result[i] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * result[k])
        // but since we overwrite B in place, we need to be careful.
        // We can compute from bottom up, because when computing result[i],
        // we need result[k] for k>i, which have already been computed.
        
        // Actually A^T B means (A^T * B)[i][j] = sum_{k=0}^{m-1} A^T[i][k] * B[k][j]
        // = sum_{k=0}^{m-1} A[k][i] * B[k][j]
        // Since A is lower triangular with unit diagonal, A[k][i] = 0 for k < i,
        // and A[i][i] = 1, so sum reduces to:
        // B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
        
        // We'll compute from bottom to top, overwriting B[i][j] as we go.
        for (long i = m-1; i >= 0; i--) {
            double sum = 0.0;
            // sum over k > i
            for (long k = i+1; k < m; k++) {
                // A is row-major, element (k,i) at index k*m + i
                sum += A[k*m + i] * B[k*n + j];
            }
            // note: B[i*n + j] still holds original B[i][j]
            B[i*n + j] = alpha * (B[i*n + j] + sum);
        }
    }
}
