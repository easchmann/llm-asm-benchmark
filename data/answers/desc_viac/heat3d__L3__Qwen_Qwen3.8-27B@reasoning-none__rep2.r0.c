#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;
    
    for (t = 0; t < tsteps; t++) {
        /* First half-step: update interior of B from A */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double val = A[idx];
                    double second_diff_x = A[(i + 1) * n * n + j * n + k] - 2.0 * val + A[(i - 1) * n * n + j * n + k];
                    double second_diff_y = A[i * n * n + (j + 1) * n + k] - 2.0 * val + A[i * n * n + (j - 1) * n + k];
                    double second_diff_z = A[i * n * n + j * n + (k + 1)] - 2.0 * val + A[i * n * n + j * n + (k - 1)];
                    B[idx] = val + 0.125 * (second_diff_x + second_diff_y + second_diff_z);
                }
            }
        }
        
        /* Second half-step: update interior of A from B */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double val = B[idx];
                    double second_diff_x = B[(i + 1) * n * n + j * n + k] - 2.0 * val + B[(i - 1) * n * n + j * n + k];
                    double second_diff_y = B[i * n * n + (j + 1) * n + k] - 2.0 * val + B[i * n * n + (j - 1) * n + k];
                    double second_diff_z = B[i * n * n + j * n + (k + 1)] - 2.0 * val + B[i * n * n + j * n + (k - 1)];
                    A[idx] = val + 0.125 * (second_diff_x + second_diff_y + second_diff_z);
                }
            }
        }
    }
}
