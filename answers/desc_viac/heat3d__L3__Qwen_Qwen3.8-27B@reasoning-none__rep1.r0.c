#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k;
    long idx;
    
    for (long step = 0; step < tsteps; step++) {
        /* Update B from A */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    idx = (i * n + j) * n + k;
                    
                    /* Get neighbors in A */
                    double center = A[idx];
                    double x_minus = A[(i - 1) * n * n + j * n + k];
                    double x_plus = A[(i + 1) * n * n + j * n + k];
                    double y_minus = A[i * n * n + (j - 1) * n + k];
                    double y_plus = A[i * n * n + (j + 1) * n + k];
                    double z_minus = A[i * n * n + j * n + (k - 1)];
                    double z_plus = A[i * n * n + j * n + (k + 1)];
                    
                    double laplacian = (x_minus - 2.0 * center + x_plus) +
                                       (y_minus - 2.0 * center + y_plus) +
                                       (z_minus - 2.0 * center + z_plus);
                    
                    B[idx] = A[idx] + 0.125 * laplacian;
                }
            }
        }
        
        /* Update A from B */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    idx = (i * n + j) * n + k;
                    
                    /* Get neighbors in B */
                    double center = B[idx];
                    double x_minus = B[(i - 1) * n * n + j * n + k];
                    double x_plus = B[(i + 1) * n * n + j * n + k];
                    double y_minus = B[i * n * n + (j - 1) * n + k];
                    double y_plus = B[i * n * n + (j + 1) * n + k];
                    double z_minus = B[i * n * n + j * n + (k - 1)];
                    double z_plus = B[i * n * n + j * n + (k + 1)];
                    
                    double laplacian = (x_minus - 2.0 * center + x_plus) +
                                       (y_minus - 2.0 * center + y_plus) +
                                       (z_minus - 2.0 * center + z_plus);
                    
                    A[idx] = B[idx] + 0.125 * laplacian;
                }
            }
        }
    }
}
