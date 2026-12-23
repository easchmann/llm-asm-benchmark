#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;
    long inner_size = (n - 2) * (n - 2) * (n - 2);
    
    // Precompute offsets for 3D indexing (last index fastest)
    // Element (i,j,k) is at (i*n + j)*n + k = i*n*n + j*n + k
    
    // We'll process interior points i=1..n-2, j=1..n-2, k=1..n-2
    // For each tstep:
    for (t = 0; t < tsteps; t++) {
        // Update B from A
        // For each interior point
        for (i = 1; i < n-1; i++) {
            long i_nn = i * n * n;
            for (j = 1; j < n-1; j++) {
                long ij_n = i_nn + j * n;
                for (k = 1; k < n-1; k++) {
                    long idx = ij_n + k;
                    double a_ijk = A[idx];
                    double sum = a_ijk;
                    
                    // x-direction neighbors
                    sum += 0.125 * (A[idx + n*n] - 2.0 * a_ijk + A[idx - n*n]);
                    // y-direction neighbors
                    sum += 0.125 * (A[idx + n] - 2.0 * a_ijk + A[idx - n]);
                    // z-direction neighbors
                    sum += 0.125 * (A[idx + 1] - 2.0 * a_ijk + A[idx - 1]);
                    
                    B[idx] = sum;
                }
            }
        }
        
        // Update A from B (swapped roles)
        for (i = 1; i < n-1; i++) {
            long i_nn = i * n * n;
            for (j = 1; j < n-1; j++) {
                long ij_n = i_nn + j * n;
                for (k = 1; k < n-1; k++) {
                    long idx = ij_n + k;
                    double b_ijk = B[idx];
                    double sum = b_ijk;
                    
                    sum += 0.125 * (B[idx + n*n] - 2.0 * b_ijk + B[idx - n*n]);
                    sum += 0.125 * (B[idx + n] - 2.0 * b_ijk + B[idx - n]);
                    sum += 0.125 * (B[idx + 1] - 2.0 * b_ijk + B[idx - 1]);
                    
                    A[idx] = sum;
                }
            }
        }
    }
}
