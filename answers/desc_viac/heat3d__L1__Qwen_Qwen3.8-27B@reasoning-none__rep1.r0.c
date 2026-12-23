#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long n2 = n * n;
    for (long t = 0; t < tsteps; t++) {
        // Pass 1: compute B from A for interior points
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                for (long k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    long idx_ip1 = ((i + 1) * n + j) * n + k;
                    long idx_im1 = ((i - 1) * n + j) * n + k;
                    long idx_jp1 = (i * n + (j + 1)) * n + k;
                    long idx_jm1 = (i * n + (j - 1)) * n + k;
                    long idx_kp1 = (i * n + j) * n + (k + 1);
                    long idx_km1 = (i * n + j) * n + (k - 1);

                    double center = A[idx];
                    double lap = (A[idx_ip1] - 2.0 * center + A[idx_im1])
                               + (A[idx_jp1] - 2.0 * center + A[idx_jm1])
                               + (A[idx_kp1] - 2.0 * center + A[idx_km1]);
                    B[idx] = center + 0.125 * lap;
                }
            }
        }

        // Pass 2: compute A from B for interior points
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                for (long k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    long idx_ip1 = ((i + 1) * n + j) * n + k;
                    long idx_im1 = ((i - 1) * n + j) * n + k;
                    long idx_jp1 = (i * n + (j + 1)) * n + k;
                    long idx_jm1 = (i * n + (j - 1)) * n + k;
                    long idx_kp1 = (i * n + j) * n + (k + 1);
                    long idx_km1 = (i * n + j) * n + (k - 1);

                    double center = B[idx];
                    double lap = (B[idx_ip1] - 2.0 * center + B[idx_im1])
                               + (B[idx_jp1] - 2.0 * center + B[idx_jm1])
                               + (B[idx_kp1] - 2.0 * center + B[idx_km1]);
                    A[idx] = center + 0.125 * lap;
                }
            }
        }
    }
}
