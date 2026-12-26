#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    for (long t = 0; t < tsteps; t++) {
        // First: update B from A
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                long base = (i * n + j) * n;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double center = A[idx];
                    B[idx] = 0.125 * (A[idx + n*n] - 2.0 * center + A[idx - n*n])
                            + 0.125 * (A[idx + n] - 2.0 * center + A[idx - n])
                            + 0.125 * (A[idx + 1] - 2.0 * center + A[idx - 1])
                            + center;
                }
            }
        }
        // Second: update A from B
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                long base = (i * n + j) * n;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double center = B[idx];
                    A[idx] = 0.125 * (B[idx + n*n] - 2.0 * center + B[idx - n*n])
                            + 0.125 * (B[idx + n] - 2.0 * center + B[idx - n])
                            + 0.125 * (B[idx + 1] - 2.0 * center + B[idx - 1])
                            + center;
                }
            }
        }
    }
}
