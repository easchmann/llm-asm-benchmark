#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Since A is unit lower triangular, its transpose is unit upper triangular.
    // We compute B = alpha * A^T * B.
    // For each column j of B, we compute the result row by row.
    // For row i of the result, it equals alpha * (sum_{k=i}^{m-1} A[k][i] * B[k][j]), where A[k][i] is the lower part of A.
    // But since A[i][i] = 1, and we only use entries below diagonal for A, the sum starts at k=i.

    for (long j = 0; j < n; j++) {
        // We process rows from bottom to top to allow in-place update.
        // For row i, we need B[k][j] for k >= i, but those are not yet overwritten
        // if we go from bottom to top. However, since we compute each row independently
        // with the original B values, we can do it directly. But careful: we need
        // B[i][j] = alpha * (sum_{k=i}^{m-1} A[k][i] * B[k][j]).
        // Since A[k][i] = 0 for k < i (upper part) and A[i][i]=1.
        // So we can compute with a running sum from bottom.
        // We'll allocate a temporary variable to hold the sum, but we can also do
        // in-place by going from bottom to top and using the original B values.
        // Since B[k][j] for k>i are already computed (they are overwritten) if we go bottom-up,
        // but we need original values. So we need to either copy or go top-down with a sum.
        // Approach: go from bottom to top and maintain a running sum, but we need original values.
        // Since we overwrite B, we should process from top to bottom but we need values from below.
        // The safe way is to compute each element using original B, but since we are overwriting,
        // we must be careful: For row i, the sum uses B[k][j] for k>i. If we process rows
        // in increasing i, those values are still original (not yet overwritten) because we
        // haven't touched rows > i yet. But we also need B[i][j] itself? Actually for row i,
        // the sum uses k=i..m-1. So we need B[i][j] (original) multiplied by 1 (diagonal).
        // So if we go from i=0 to m-1, all B[k][j] for k>=i are original, because we haven't processed them yet.
        // However, after we compute new B[i][j], we overwrite it, but that doesn't affect later
        // rows (which need k > i, i.e., rows below). So going top-down works.
        // So algorithm per column:
        //   For i from 0 to m-1:
        //     sum = 0
        //     for k = i to m-1:
        //       sum += A[k*m + i] * B[k*n + j]   // B[k][j] original
        //     B[i*n + j] = alpha * sum
        // But note: A[k*m + i] is the element at row k, column i. For k>i, it's below diagonal, used.
        // For k=i, A[i*m + i] is not used (ignored) but taken as 1, so we add 1 * B[i][j].
        // So we can rewrite: sum = B[i][j] + sum_{k=i+1}^{m-1} A[k*m + i] * B[k][j]
        // That is efficient.
        // Implementation:
        for (long i = 0; i < m; i++) {
            double sum = B[i*n + j]; // diagonal unit
            for (long k = i+1; k < m; k++) {
                sum += A[k*m + i] * B[k*n + j];
            }
            B[i*n + j] = alpha * sum;
        }
    }
}
