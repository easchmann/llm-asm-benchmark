```c
#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    long i, j, t;
    long inner = n - 2; // number of interior rows/cols
    
    for (t = 0; t < tsteps; t++) {
        // Jacobi step: compute B from A
        for (i = 1; i <= inner; i++) {
            for (j = 1; j <= inner; j++) {
                long idx = i*n + j;
                B[idx] = 0.2 * (A[idx] + A[idx-1] + A[idx+1] + A[idx+n] + A[idx-n]);
            }
        }
        // Jacobi step: compute A from B
        for (i = 1; i <= inner; i++) {
            for (j = 1; j <= inner; j++) {
                long idx = i*n + j;
                A[idx] = 0.2 * (B[idx] + B[idx-1] + B[idx+1] + B[idx+n] + B[idx-n]);
            }
        }
    }
}
