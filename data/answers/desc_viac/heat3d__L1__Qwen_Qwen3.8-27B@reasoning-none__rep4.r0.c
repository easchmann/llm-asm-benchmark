#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long n2 = n * n;
    
    for (long t = 0; t < tsteps; t++) {
        // First half: compute B from A for interior points
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                for (long k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double center = A[idx];
                    double lap = (A[idx + 1] - 2.0 * center + A[idx - 1])
                               + (A[idx + n2] - 2.0 * center + A[idx - n2])
                               + (A[idx + n] - 2.0 * center + A[idx - n]);
                    B[idx] = center + 0.125 * lap;
                }
            }
        }
        
        // Second half: compute A from B for interior points
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                for (long k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double center = B[idx];
                    double lap = (B[idx + 1] - 2.0 * center + B[idx - 1])
                               + (B[idx + n2] - 2.0 * center + B[idx - n2])
                               + (B[idx + n] - 2.0 * center + B[idx - n]);
                    A[idx] = center + 0.125 * lap;
                }
            }
        }
    }
}
