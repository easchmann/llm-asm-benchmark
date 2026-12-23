#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // B = alpha * A^T * B
    // A is unit lower triangular, row-major, m x m
    // B is m x n, row-major, overwritten with result
    
    // Since A is unit lower triangular, A^T is upper triangular with unit diagonal.
    // We compute C = A^T * B, then scale by alpha.
    
    // We can compute in-place using a temporary buffer for each column,
    // but to avoid extra allocation we'll process column by column using
    // the fact that for each column j of B:
    // new_B[i][j] = alpha * ( sum_{k=i}^{m-1} A^T[i][k] * B[k][j] )
    // Since A^T[i][k] = A[k][i] (because original A is lower triangular),
    // and A^T is upper triangular, so sum only for k >= i.
    // For k = i, A[i][i] = 1 (unit diagonal). For k > i, A[k][i] is stored below diagonal.
    
    // We'll process each column of B independently.
    // For each column, we update from bottom to top to use overwritten values correctly? 
    // Actually since A^T is upper triangular, for a fixed column j, the new value at row i
    // depends on B[k][j] for k >= i. If we update in place from bottom (i = m-1) up to 0,
    // then when computing row i, all B[k][j] for k > i have already been overwritten with new values?
    // Wait: new_B[i] uses original B[k] for k >= i. If we update from bottom, for k > i they are already overwritten.
    // But the formula uses original B[k] for k > i. So we cannot use overwritten values.
    // Therefore we must compute each new_B[i] using the original B values from the current column.
    // Since we are in-place, we need to save the original values before overwriting.
    // One approach: use a temporary column buffer of size m.
    // Since n can be large, allocate temp per column on stack? m is runtime, so use malloc? 
    // But requirement says only <math.h> included. So we cannot use malloc.
    // Alternative: process each column with a temporary array of size m on stack using VLA? C11 allows VLA if compiler supports, but maybe better to avoid.
    // Another approach: for each column, compute new values into a temp array of fixed maximum? No, m is runtime.
    // We can also compute in place using forward substitution? Let's think:
    // new_B = alpha * A^T * B.
    // For each column j, let x_i = new_B[i][j], b_i = B[i][j] (original).
    // Then x_i = alpha * ( sum_{k=i}^{m-1} A[k][i] * b_k ) because A^T[i][k] = A[k][i] and A^T upper triangular.
    // Note A[i][i]=1 so term k=i gives alpha * 1 * b_i.
    // So x_i = alpha * b_i + alpha * sum_{k=i+1}^{m-1} A[k][i] * b_k.
    // This is like a back-substitution? Actually it's a forward? Since x_i depends on b_k for k>i (higher indices), we can compute from bottom up if we have b_k original.
    // But we need original b_k. If we update b_i to x_i, then later computing x_{i-1} needs original b_{i-1} and b_k for k>=i, but b_i is now overwritten.
    // So we cannot use the same column's updated values. We need a copy.
    
    // Since we cannot allocate dynamic memory, we can process each column by copying the column into a temporary buffer of size m? But m is runtime, cannot use variable length array? VLA is allowed in C11 but it's optional? GCC supports VLAs. However the requirement says plain C11, gcc on x86-64, so VLA is fine. But to be safe, we can use a fixed small buffer? No.
    // We can use a temporary array of size m using VLA: double temp[m]; That's allowed in C11 with GCC.
    // Alternatively, we can process row by row using a different scheme: since we need original B for each column, we could copy entire B to a temp matrix? That would require m*n doubles, which could be large but doable with VLA? double temp[m][n] is not VLA in two dimensions? Actually double (*temp)[n] = malloc... but no malloc.
    // Better to process each column with a VLA of size m.
    
    // So for each column j (0..n-1):
    //   copy B[0..m-1][j] to temp[0..m-1]
    //   then for i from m-1 down to 0:
    //      sum = 0
    //      for k = i+1 to m-1: sum += A[k*m + i] * temp[k]
    //      B[i*n + j] = alpha * (temp[i] + sum)   // since A[i][i]=1
    // This works because temp holds original values.
    
    // This is O(m^2 * n) time, which is fine.
    
    for (long j = 0; j < n; ++j) {
        // temporary array for original column values
        double temp[m];
        for (long i = 0; i < m; ++i) {
            temp[i] = B[i*n + j];
        }
        // compute new values from bottom to top
        for (long i = m-1; i >= 0; --i) {
            double sum = 0.0;
            // A[k][i] for k>i (below diagonal) is at index k*m + i
            for (long k = i+1; k < m; ++k) {
                sum += A[k*m + i] * temp[k];
            }
            B[i*n + j] = alpha * (temp[i] + sum);
        }
    }
}
