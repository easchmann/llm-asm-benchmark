#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Since A is unit lower triangular and we need A^T * B:
    // (A^T * B)[i][j] = sum_{k=0}^{m-1} A[k][i] * B[k][j]
    // because A is unit lower triangular, A[k][i] = 0 if k < i,
    // and for k == i, A[i][i] = 1.
    // So we only need k >= i, and we can skip multiplication for k == i.
    
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            // compute sum_{k=i}^{m-1} A[k][i] * B[k][j]
            double sum = B[i * n + j]; // k=i, A[i][i] = 1 (unit diagonal)
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = sum * alpha;
        }
    }
}
