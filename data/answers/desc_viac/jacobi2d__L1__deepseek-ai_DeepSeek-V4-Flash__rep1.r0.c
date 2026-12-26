```c
#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    long i, j, t;
    double *src, *dst, *tmp;
    
    for (t = 0; t < tsteps; t++) {
        // Update B from A
        for (i = 1; i < n-1; i++) {
            for (j = 1; j < n-1; j++) {
                long idx = i*n + j;
                B[idx] = 0.2 * (A[idx] + A[idx-1] + A[idx+1] + 
                               A[idx+n] + A[idx-n]);
            }
        }
        
        // Update A from B
        for (i = 1; i < n-1; i++) {
            for (j = 1; j < n-1; j++) {
                long idx = i*n + j;
                A[idx] = 0.2 * (B[idx] + B[idx-1] + B[idx+1] + 
                               B[idx+n] + B[idx-n]);
            }
        }
    }
}
