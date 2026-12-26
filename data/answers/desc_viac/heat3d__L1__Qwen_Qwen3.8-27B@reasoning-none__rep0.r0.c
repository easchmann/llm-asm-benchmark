void heat3d(long tsteps, long n, double *A, double *B)
{
    long i, j, k, t;
    
    for (t = 0; t < tsteps; t++) {
        // Compute B from A (A -> B)
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    B[idx] = A[idx]
                        + 0.125 * (A[idx + n * n] - 2.0 * A[idx] + A[idx - n * n])
                        + 0.125 * (A[idx + n] - 2.0 * A[idx] + A[idx - n])
                        + 0.125 * (A[idx + 1] - 2.0 * A[idx] + A[idx - 1]);
                }
            }
        }
        
        // Compute A from B (B -> A)
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    A[idx] = B[idx]
                        + 0.125 * (B[idx + n * n] - 2.0 * B[idx] + B[idx - n * n])
                        + 0.125 * (B[idx + n] - 2.0 * B[idx] + B[idx - n])
                        + 0.125 * (B[idx + 1] - 2.0 * B[idx] + B[idx - 1]);
                }
            }
        }
    }
}
