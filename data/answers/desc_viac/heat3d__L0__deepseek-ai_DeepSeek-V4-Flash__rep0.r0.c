#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    const double c = 0.125;
    long n2 = n * n;
    
    for (long t = 0; t < tsteps; t++) {
        // First pass: compute B from A
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                long base = (i * n + j) * n;
                long base_prev_i = ((i - 1) * n + j) * n;
                long base_next_i = ((i + 1) * n + j) * n;
                long base_prev_j = (i * n + (j - 1)) * n;
                long base_next_j = (i * n + (j + 1)) * n;
                
                for (long k = 1; k < n - 1; k++) {
                    double center = A[base + k];
                    double val = c * (A[base_next_i + k] - 2.0 * center + A[base_prev_i + k])
                               + c * (A[base_next_j + k] - 2.0 * center + A[base_prev_j + k])
                               + c * (A[base + k + 1] - 2.0 * center + A[base + k - 1])
                               + center;
                    B[base + k] = val;
                }
            }
        }
        
        // Second pass: compute A from B
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                long base = (i * n + j) * n;
                long base_prev_i = ((i - 1) * n + j) * n;
                long base_next_i = ((i + 1) * n + j) * n;
                long base_prev_j = (i * n + (j - 1)) * n;
                long base_next_j = (i * n + (j + 1)) * n;
                
                for (long k = 1; k < n - 1; k++) {
                    double center = B[base + k];
                    double val = c * (B[base_next_i + k] - 2.0 * center + B[base_prev_i + k])
                               + c * (B[base_next_j + k] - 2.0 * center + B[base_prev_j + k])
                               + c * (B[base + k + 1] - 2.0 * center + B[base + k - 1])
                               + center;
                    A[base + k] = val;
                }
            }
        }
    }
}
