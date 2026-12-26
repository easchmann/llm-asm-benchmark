#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    for (long t = 0; t < tsteps; t++) {
        // Compute B from A
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                long base = (i * n + j) * n;
                long base_i_plus = ((i + 1) * n + j) * n;
                long base_i_minus = ((i - 1) * n + j) * n;
                long base_j_plus = (i * n + (j + 1)) * n;
                long base_j_minus = (i * n + (j - 1)) * n;
                for (long k = 1; k < n - 1; k++) {
                    double center = A[base + k];
                    double val = 0.125 * (A[base_i_plus + k] - 2.0 * center + A[base_i_minus + k])
                               + 0.125 * (A[base_j_plus + k] - 2.0 * center + A[base_j_minus + k])
                               + 0.125 * (A[base + k + 1] - 2.0 * center + A[base + k - 1])
                               + center;
                    B[base + k] = val;
                }
            }
        }
        // Compute A from B
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                long base = (i * n + j) * n;
                long base_i_plus = ((i + 1) * n + j) * n;
                long base_i_minus = ((i - 1) * n + j) * n;
                long base_j_plus = (i * n + (j + 1)) * n;
                long base_j_minus = (i * n + (j - 1)) * n;
                for (long k = 1; k < n - 1; k++) {
                    double center = B[base + k];
                    double val = 0.125 * (B[base_i_plus + k] - 2.0 * center + B[base_i_minus + k])
                               + 0.125 * (B[base_j_plus + k] - 2.0 * center + B[base_j_minus + k])
                               + 0.125 * (B[base + k + 1] - 2.0 * center + B[base + k - 1])
                               + center;
                    A[base + k] = val;
                }
            }
        }
    }
}
