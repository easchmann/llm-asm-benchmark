#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    long i, j, t;
    
    for (t = 0; t < tsteps; t++) {
        /* First sweep: compute B from A */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                double center = A[i * n + j];
                double left   = A[i * n + (j - 1)];
                double right  = A[i * n + (j + 1)];
                double down   = A[(i + 1) * n + j];
                double up     = A[(i - 1) * n + j];
                B[i * n + j] = 0.2 * (center + left + right + down + up);
            }
        }
        
        /* Second sweep: compute A from B */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                double center = B[i * n + j];
                double left   = B[i * n + (j - 1)];
                double right  = B[i * n + (j + 1)];
                double down   = B[(i + 1) * n + j];
                double up     = B[(i - 1) * n + j];
                A[i * n + j] = 0.2 * (center + left + right + down + up);
            }
        }
    }
}
