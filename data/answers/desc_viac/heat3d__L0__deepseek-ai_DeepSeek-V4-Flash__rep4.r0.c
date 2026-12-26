#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;
    for (t = 0; t < tsteps; t++) {
        // First sweep: compute B from A
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                for (k = 1; k < n - 1; k++) {
                    double center = A[((i) * n + (j)) * n + (k)];
                    double sum = 0.0;
                    sum += A[((i + 1) * n + (j)) * n + (k)] - 2.0 * center + A[((i - 1) * n + (j)) * n + (k)];
                    sum += A[((i) * n + (j + 1)) * n + (k)] - 2.0 * center + A[((i) * n + (j - 1)) * n + (k)];
                    sum += A[((i) * n + (j)) * n + (k + 1)] - 2.0 * center + A[((i) * n + (j)) * n + (k - 1)];
                    B[((i) * n + (j)) * n + (k)] = 0.125 * sum + center;
                }
            }
        }
        // Second sweep: compute A from B
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                for (k = 1; k < n - 1; k++) {
                    double center = B[((i) * n + (j)) * n + (k)];
                    double sum = 0.0;
                    sum += B[((i + 1) * n + (j)) * n + (k)] - 2.0 * center + B[((i - 1) * n + (j)) * n + (k)];
                    sum += B[((i) * n + (j + 1)) * n + (k)] - 2.0 * center + B[((i) * n + (j - 1)) * n + (k)];
                    sum += B[((i) * n + (j)) * n + (k + 1)] - 2.0 * center + B[((i) * n + (j)) * n + (k - 1)];
                    A[((i) * n + (j)) * n + (k)] = 0.125 * sum + center;
                }
            }
        }
    }
}
