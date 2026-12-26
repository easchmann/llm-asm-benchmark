void heat3d(long tsteps, long n, double *A, double *B)
{
    long i, j, k;
    long n2 = n * n;
    
    for (long step = 0; step < tsteps; step++) {
        /* Update B from A */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                for (k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double a_i_j_k = A[idx];
                    double laplacian = 
                        A[idx + 1] - 2.0 * a_i_j_k + A[idx - 1] +
                        A[idx + n2] - 2.0 * a_i_j_k + A[idx - n2] +
                        A[idx + n] - 2.0 * a_i_j_k + A[idx - n];
                    B[idx] = a_i_j_k + 0.125 * laplacian;
                }
            }
        }
        
        /* Update A from B */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                for (k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double b_i_j_k = B[idx];
                    double laplacian = 
                        B[idx + 1] - 2.0 * b_i_j_k + B[idx - 1] +
                        B[idx + n2] - 2.0 * b_i_j_k + B[idx - n2] +
                        B[idx + n] - 2.0 * b_i_j_k + B[idx - n];
                    A[idx] = b_i_j_k + 0.125 * laplacian;
                }
            }
        }
    }
}
