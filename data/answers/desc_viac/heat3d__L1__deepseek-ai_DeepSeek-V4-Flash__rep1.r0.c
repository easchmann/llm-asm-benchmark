#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long inner = n - 2;
    
    for (long t = 0; t < tsteps; t++) {
        // First pass: update B from A
        for (long i = 1; i <= inner; i++) {
            for (long j = 1; j <= inner; j++) {
                long base = (i * n + j) * n;
                for (long k = 1; k <= inner; k++) {
                    long idx = base + k;
                    long idx_i_plus = idx + n * n;
                    long idx_i_minus = idx - n * n;
                    long idx_j_plus = idx + n;
                    long idx_j_minus = idx - n;
                    long idx_k_plus = idx + 1;
                    long idx_k_minus = idx - 1;
                    
                    double a = A[idx];
                    double laplacian = 
                        0.125 * (A[idx_i_plus] - 2.0 * a + A[idx_i_minus]) +
                        0.125 * (A[idx_j_plus] - 2.0 * a + A[idx_j_minus]) +
                        0.125 * (A[idx_k_plus] - 2.0 * a + A[idx_k_minus]);
                    
                    B[idx] = a + laplacian;
                }
            }
        }
        
        // Second pass: update A from B
        for (long i = 1; i <= inner; i++) {
            for (long j = 1; j <= inner; j++) {
                long base = (i * n + j) * n;
                for (long k = 1; k <= inner; k++) {
                    long idx = base + k;
                    long idx_i_plus = idx + n * n;
                    long idx_i_minus = idx - n * n;
                    long idx_j_plus = idx + n;
                    long idx_j_minus = idx - n;
                    long idx_k_plus = idx + 1;
                    long idx_k_minus = idx - 1;
                    
                    double b = B[idx];
                    double laplacian = 
                        0.125 * (B[idx_i_plus] - 2.0 * b + B[idx_i_minus]) +
                        0.125 * (B[idx_j_plus] - 2.0 * b + B[idx_j_minus]) +
                        0.125 * (B[idx_k_plus] - 2.0 * b + B[idx_k_minus]);
                    
                    A[idx] = b + laplacian;
                }
            }
        }
    }
}
