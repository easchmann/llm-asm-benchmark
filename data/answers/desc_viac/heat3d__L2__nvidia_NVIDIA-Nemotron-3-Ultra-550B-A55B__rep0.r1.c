#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long n2 = n * n;

    for (long t = 0; t < tsteps; t++) {
        /* B = A + 0.125 * (D_i + D_j + D_k) A */
        for (long i = 1; i < n - 1; i++) {
            long i_n2   = i * n2;
            long im1_n2 = (i - 1) * n2;
            long ip1_n2 = (i + 1) * n2;

            for (long j = 1; j < n - 1; j++) {
                long base      = i_n2 + j * n;
                long base_jm1  = i_n2 + (j - 1) * n;
                long base_jp1  = i_n2 + (j + 1) * n;
                long base_im1  = im1_n2 + j * n;
                long base_ip1  = ip1_n2 + j * n;

                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double center = A[idx];
                    double di = A[base_ip1 + k] - 2.0 * center + A[base_im1 + k];
                    double dj = A[base_jp1 + k] - 2.0 * center + A[base_jm1 + k];
                    double dk = A[idx + 1] - 2.0 * center + A[idx - 1];
                    B[idx] = center + 0.125 * (di + dj + dk);
                }
            }
        }

        /* A = B + 0.125 * (D_i + D_j + D_k) B */
        for (long i = 1; i < n - 1; i++) {
            long i_n2   = i * n2;
            long im1_n2 = (i - 1) * n2;
            long ip1_n2 = (i + 1) * n2;

            for (long j = 1; j < n - 1; j++) {
                long base      = i_n2 + j * n;
                long base_jm1  = i_n2 + (j - 1) * n;
                long base_jp1  = i_n2 + (j + 1) * n;
                long base_im1  = im1_n2 + j * n;
                long base_ip1  = ip1_n2 + j * n;

                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double center = B[idx];
                    double di = B[base_ip1 + k] - 2.0 * center + B[base_im1 + k];
                    double dj = B[base_jp1 + k] - 2.0 * center + B[base_jm1 + k];
                    double dk = B[idx + 1] - 2.0 * center + B[idx - 1];
                    A[idx] = center + 0.125 * (di + dj + dk);
                }
            }
        }
    }
}
