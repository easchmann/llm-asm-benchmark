#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long n2 = n * n;
    
    for (long step = 0; step < tsteps; step++) {
        /* First half-step: A -> B */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                for (long k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double a_idx = A[idx];
                    
                    /* Second difference along i-axis */
                    double d_i = A[(idx - n2)] - 2.0 * a_idx + A[(idx + n2)];
                    /* Second difference along j-axis */
                    double d_j = A[(idx - n)] - 2.0 * a_idx + A[(idx + n)];
                    /* Second difference along k-axis */
                    double d_k = A[(idx - 1)] - 2.0 * a_idx + A[(idx + 1)];
                    
                    B[idx] = a_idx + 0.125 * (d_i + d_j + d_k);
                }
            }
        }
        
        /* Second half-step: B -> A */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                for (long k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double b_idx = B[idx];
                    
                    /* Second difference along i-axis */
                    double d_i = B[(idx - n2)] - 2.0 * b_idx + B[(idx + n2)];
                    /* Second difference along j-axis */
                    double d_j = B[(idx - n)] - 2.0 * b_idx + B[(idx + n)];
                    /* Second difference along k-axis */
                    double d_k = B[(idx - 1)] - 2.0 * b_idx + B[(idx + 1)];
                    
                    A[idx] = b_idx + 0.125 * (d_i + d_j + d_k);
                }
            }
        }
    }
}
