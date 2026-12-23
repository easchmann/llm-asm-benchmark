```c
#include <stddef.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    long i, j, t;
    double *src, *dst, *tmp;
    
    for (t = 0; t < tsteps; t++) {
        // Update B from A
        src = A;
        dst = B;
        for (i = 1; i < n-1; i++) {
            for (j = 1; j < n-1; j++) {
                dst[i*n + j] = 0.2 * (src[i*n + j] +
                                      src[i*n + (j-1)] +
                                      src[i*n + (j+1)] +
                                      src[(i-1)*n + j] +
                                      src[(i+1)*n + j]);
            }
        }
        
        // Update A from B
        tmp = src;
        src = dst;
        dst = tmp;
        for (i = 1; i < n-1; i++) {
            for (j = 1; j < n-1; j++) {
                dst[i*n + j] = 0.2 * (src[i*n + j] +
                                      src[i*n + (j-1)] +
                                      src[i*n + (j+1)] +
                                      src[(i-1)*n + j] +
                                      src[(i+1)*n + j]);
            }
        }
    }
}
