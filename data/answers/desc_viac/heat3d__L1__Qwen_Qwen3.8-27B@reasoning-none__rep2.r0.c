#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;
    
    for (t = 0; t < tsteps; t++) {
        /* First half: compute B from A for interior points */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double center = A[idx];
                    double up = A[(i + 1) * n * n + j * n + k];
                    double down = A[(i - 1) * n * n + j * n + k];
                    double right = A[i * n * n + (j + 1) * n + k];
                    double left = A[i * n * n + (j - 1) * n + k];
                    double forward = A[i * n * n + j * n + (k + 1)];
                    double backward = A[i * n * n + j * n + (k - 1)];
                    
                    double lap = (up - 2.0 * center + down)
                               + (right - 2.0 * center + left)
                               + (forward - 2.0 * center + backward);
                    
                    B[idx] = center + 0.125 * lap;
                }
            }
        }
        
        /* Second half: compute A from B for interior points */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double center = B[idx];
                    double up = B[(i + 1) * n * n + j * n + k];
                    double down = B[(i - 1) * n * n + j * n + k];
                    double right = B[i * n * n + (j + 1) * n + k];
                    double left = B[i * n * n + (j - 1) * n + k];
                    double forward = B[i * n * n + j * n + (k + 1)];
                    double backward = B[i * n * n + j * n + (k - 1)];
                    
                    double lap = (up - 2.0 * center + down)
                               + (right - 2.0 * center + left)
                               + (forward - 2.0 * center + backward);
                    
                    A[idx] = center + 0.125 * lap;
                }
            }
        }
    }
}
