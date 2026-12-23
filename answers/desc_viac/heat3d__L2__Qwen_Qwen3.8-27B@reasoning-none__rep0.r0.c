void heat3d(long tsteps, long n, double *A, double *B)
{
    long i, j, k, t;
    
    for (t = 0; t < tsteps; t++) {
        /* First step: compute B from A for interior points */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double Ai = A[idx];
                    double Di = A[idx + n * n] - 2.0 * Ai + A[idx - n * n];
                    double Dj = A[idx + n] - 2.0 * Ai + A[idx - n];
                    double Dk = A[idx + 1] - 2.0 * Ai + A[idx - 1];
                    B[idx] = Ai + 0.125 * (Di + Dj + Dk);
                }
            }
        }
        
        /* Second step: compute A from B for interior points */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double Bi = B[idx];
                    double Di = B[idx + n * n] - 2.0 * Bi + B[idx - n * n];
                    double Dj = B[idx + n] - 2.0 * Bi + B[idx - n];
                    double Dk = B[idx + 1] - 2.0 * Bi + B[idx - 1];
                    A[idx] = Bi + 0.125 * (Di + Dj + Dk);
                }
            }
        }
    }
}
