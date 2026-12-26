#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;
    long n2 = n * n;
    double *src, *dst, *tmp;
    
    for (t = 0; t < tsteps; t++) {
        // First substep: compute B from A
        src = A;
        dst = B;
        for (i = 1; i < n-1; i++) {
            for (j = 1; j < n-1; j++) {
                long base = (i*n + j)*n;
                long base_prev_i = ((i-1)*n + j)*n;
                long base_next_i = ((i+1)*n + j)*n;
                long base_prev_j = (i*n + (j-1))*n;
                long base_next_j = (i*n + (j+1))*n;
                for (k = 1; k < n-1; k++) {
                    long idx = base + k;
                    double a = src[idx];
                    double di = src[base_next_i + k] - 2.0*a + src[base_prev_i + k];
                    double dj = src[base_next_j + k] - 2.0*a + src[base_prev_j + k];
                    double dk = src[idx+1] - 2.0*a + src[idx-1];
                    dst[idx] = a + 0.125 * (di + dj + dk);
                }
            }
        }
        
        // Second substep: compute A from B
        src = B;
        dst = A;
        for (i = 1; i < n-1; i++) {
            for (j = 1; j < n-1; j++) {
                long base = (i*n + j)*n;
                long base_prev_i = ((i-1)*n + j)*n;
                long base_next_i = ((i+1)*n + j)*n;
                long base_prev_j = (i*n + (j-1))*n;
                long base_next_j = (i*n + (j+1))*n;
                for (k = 1; k < n-1; k++) {
                    long idx = base + k;
                    double b = src[idx];
                    double di = src[base_next_i + k] - 2.0*b + src[base_prev_i + k];
                    double dj = src[base_next_j + k] - 2.0*b + src[base_prev_j + k];
                    double dk = src[idx+1] - 2.0*b + src[idx-1];
                    dst[idx] = b + 0.125 * (di + dj + dk);
                }
            }
        }
    }
}
