```c
#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // A is m x m unit lower triangular, stored row-major.
    // B is m x n, stored row-major.
    // Compute B = alpha * A^T * B, overwriting B.
    //
    // Since A is unit lower triangular, A^T is upper triangular with ones on diagonal.
    // For each column j of B, we compute new_B[i][j] = alpha * sum_{k=0}^{m-1} A^T[i][k] * old_B[k][j]
    // but A^T[i][k] = A[k][i] (since transpose).
    // So new_B[i][j] = alpha * ( B[i][j] + sum_{k>i} A[k][i] * B[k][j] )
    // because A^T[i][k] = 0 for k < i (strictly lower of A^T is zero, diagonal is 1).
    // Actually careful: A is lower triangular, so A[k][i] (with k row, i column) is nonzero only if k > i.
    // For A^T[i][k] = A[k][i], so for k>i, we have A[k][i] (below diagonal) nonzero.
    // So new_B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
    // We must use old B values on RHS, so we'll do a backward substitution style (from bottom up)
    // because later rows of B are needed for earlier rows.
    
    // Process each column independently.
    for (long j = 0; j < n; j++) {
        // For each column, we compute new values for all rows.
        // We'll work from bottom row upward, storing old values in temporary? 
        // Actually we can compute in-place from bottom to top because for row i,
        // we need B[k][j] for k>i, which we have already updated to new values? 
        // Careful: new_B[i] depends on old_B[k] for k>i. If we go from bottom to top,
        // when computing new_B[i], the B[k][j] for k>i have already been overwritten with new values.
        // But those new values are alpha * (old_B[k] + ... ) but they include contributions from lower rows.
        // However, the formula for new_B[i] uses old_B[k] (the original input B) not new ones.
        // So we cannot overwrite B[k][j] before using it for higher rows.
        // Therefore we must either use a temporary array for the column or compute from top to bottom using a copy.
        // Since we only have one B matrix, we need to store old column values.
        // Approach: for each column, copy the old column into a temporary array, then compute new values.
        // But we can also do it without extra storage if we are careful: 
        // We can compute new_B[i] = alpha * (old_B[i] + sum_{k>i} A[k][i] * new_B[k]?) No, that's wrong because the formula uses old_B[k].
        // Actually let's derive: B = alpha A^T B. Let C = B_new, B_old = B_input.
        // C[i][j] = alpha * sum_k A^T[i][k] B_old[k][j] = alpha * ( B_old[i][j] + sum_{k>i} A[k][i] B_old[k][j] )
        // So C[i] depends on B_old[k] for k>i. So if we overwrite B_old[k] with C[k] before computing C[i],
        // we lose the old B_old[k]. Therefore we need to store the old column.
        // Since we can only include <math.h> but not <stdlib.h> or <string.h>, we cannot allocate dynamically.
        // But we can use a local array of size m? m is runtime, so VLA is allowed in C11? 
        // The requirement says "Do not include <stdlib.h>" but we can still use VLA if supported by gcc.
        // However, the standard says VLA are optional, but gcc supports them. To be safe, we can use a 
        // fixed maximum? But m can be arbitrarily large. So we need a different approach.
        // 
        // Alternative: Since A is lower triangular, the transformation B = alpha A^T B is a forward substitution
        // if we process rows from top to bottom? Let's think again.
        // 
        // Let's write the equation for each row i:
        // new_B[i] = alpha * ( old_B[i] + sum_{k>i} A[k][i] * old_B[k] )
        // This is like a triangular solve: new_B[i] = alpha * ( old_B[i] + sum_{k>i} A[k][i] * old_B[k] )
        // If we process from bottom to top, we know old_B[k] for k>i only if we haven't overwritten them.
        // But we have to overwrite B[i] eventually. So we can store the old value of B[i] before overwriting.
        // Actually we can process from bottom to top, and maintain a running sum? 
        // For each i, we need the sum over k>i. If we go from i=m-1 down to 0:
        // For i = m-1, sum is empty, new_B[m-1] = alpha * old_B[m-1].
        // For i = m-2, sum = A[m-1][m-2] * old_B[m-1]. But old_B[m-1] we have already overwritten with new_B[m-1] if we processed bottom up.
        // So that's wrong. So we cannot overwrite old_B[m-1] before using it for i=m-2.
        // 
        // We could process top-down but store the old column in a temporary of size m. 
        // Since m is runtime, we can use a VLA. But the problem says "Do not include <stdlib.h>" but VLA is part of C11 
        // but optional. gcc supports it. We can use double temp[m]; This is allowed in gnu89, c99, c11. 
        // However, the requirement says "Plain C11" – VLA is optional but gcc accepts it. To be safe, we can use
        // a fixed-size array? No, m can be large. So we need VLA or a different method.
        // 
        // Another way: we can compute the entire product by traversing the columns and using the fact that 
        // the transformation is upper triangular in A^T. We can do this with a two-pass approach per column:
        // First, compute for each row the sum of contributions from lower rows, but store these sums in a temporary
        // array of size m. Then finally assign. That still requires temporary of size m.
        // 
        // Since the problem allows <math.h> only, and doesn't forbid VLAs, we can use a VLA. But the problem statement 
        // says "Do not use inline assembly or SIMD intrinsics." It doesn't forbid VLA. 
        // However, VLAs are not required by C11, but gcc supports them. The problem says "compiled with gcc on x86-64", 
        // so we can assume VLA support. We'll use a VLA of size m for each column.
        // 
        // But careful: the function signature has no other parameters, so we cannot pass a workspace. We can declare 
        // double temp[m]; inside the function. That's fine.
        // 
        // Let's implement:
        
        // For each column j:
        //    double old[m];
        //    for i=0..m-1: old[i] = B[i*n + j];
        //    for i=0..m-1:
        //        double sum = 0.0;
        //        for k=i+1..m-1: sum += A[k*m + i] * old[k];
        //        B[i*n + j] = alpha * (old[i] + sum);
        // 
        // That uses O(m) extra per column. Total O(m*n) extra – actually we can reuse the same temp for each column.
        // We'll declare double temp[m]; outside the column loop and use it.
        
        // But we must be careful: A is unit lower triangular, so A[i*m + i] is not used; we ignore it.
        // In the sum we use A[k*m + i] for k>i. That's correct.
        
    }
    
    // Implementation:
    // Actually we need to process all columns. We'll do:
    double temp[m]; // VLA
    
    for (long j = 0; j < n; j++) {
        // Save old column
        for (long i = 0; i < m; i++) {
            temp[i] = B[i*n + j];
        }
        // Compute new values
        for (long i = 0; i < m; i++) {
            double sum = 0.0;
            for (long k = i+1; k < m; k++) {
                sum += A[k*m + i] * temp[k];
            }
            B[i*n + j] = alpha * (temp[i] + sum);
        }
    }
}
