#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;
    long n2 = n * n;
    double *src, *dst;
    
    for (t = 0; t < tsteps; t++) {
        // First sub-step: compute B from A
        src = A;
        dst = B;
        for (i = 1; i < n-1; i++) {
            for (j = 1; j < n-1; j++) {
                for (k = 1; k < n-1; k++) {
                    long idx = i*n2 + j*n + k;
                    double val = src[idx] * (1.0 - 2.0*0.125*3) + 
                                 0.125 * (src[idx-n2] + src[idx+n2] +
                                          src[idx-n] + src[idx+n] +
                                          src[idx-1] + src[idx+1]);
                    dst[idx] = val;
                }
            }
        }
        
        // Second sub-step: compute A from B
        src = B;
        dst = A;
        for (i = 1; i < n-1; i++) {
            for (j = 1; j < n-1; j++) {
                for (k = 1; k < n-1; k++) {
                    long idx = i*n2 + j*n + k;
                    double val = src[idx] * (1.0 - 2.0*0.125*3) + 
                                 0.125 * (src[idx-n2] + src[idx+n2] +
                                          src[idx-n] + src[idx+n] +
                                          src[idx-1] + src[idx+1]);
                    dst[idx] = val;
                }
            }
        }
    }
}
