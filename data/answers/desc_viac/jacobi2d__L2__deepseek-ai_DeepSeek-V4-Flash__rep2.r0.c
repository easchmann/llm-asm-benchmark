```c
#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    // Loop over time steps
    for (long t = 0; t < tsteps; t++) {
        // First update: compute B from A
        for (long i = 1; i < n-1; i++) {
            long base = i*n;
            for (long j = 1; j < n-1; j++) {
                long idx = base + j;
                B[idx] = 0.2 * (A[idx] + A[idx-1] + A[idx+1] + A[idx+n] + A[idx-n]);
            }
        }
        // Second update: compute A from B
        for (long i = 1; i < n-1; i++) {
            long base = i*n;
            for (long j = 1; j < n-1; j++) {
                long idx = base + j;
                A[idx] = 0.2 * (B[idx] + B[idx-1] + B[idx+1] + B[idx+n] + B[idx-n]);
            }
        }
    }
}
