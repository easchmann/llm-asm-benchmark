#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    const long interior = n - 2;
    const double c0 = 1.0 - 0.125 * 6.0;  // 1 - 0.75 = 0.25
    const double c1 = 0.125;
    
    for (long t = 0; t < tsteps; t++) {
        // Update B from A
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                long base = (i * n + j) * n;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double v = A[idx];
                    double sum = c0 * v
                        + c1 * (A[idx + n*n] + A[idx - n*n]   // i+1, i-1
                               + A[idx + n]   + A[idx - n]    // j+1, j-1
                               + A[idx + 1]   + A[idx - 1]);  // k+1, k-1
                    B[idx] = sum;
                }
            }
        }
        
        // Update A from B
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                long base = (i * n + j) * n;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double v = B[idx];
                    double sum = c0 * v
                        + c1 * (B[idx + n*n] + B[idx - n*n]
                               + B[idx + n]   + B[idx - n]
                               + B[idx + 1]   + B[idx - 1]);
                    A[idx] = sum;
                }
            }
        }
    }
}
