```c
#include <math.h>

void jacobi1d(long tsteps, long n, double *A, double *B) {
    long t, i;
    double *src, *dst, *tmp;
    
    for (t = 0; t < tsteps; t++) {
        // Compute B from A
        for (i = 1; i < n-1; i++) {
            B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
        }
        // Compute A from B
        for (i = 1; i < n-1; i++) {
            A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
        }
    }
}
