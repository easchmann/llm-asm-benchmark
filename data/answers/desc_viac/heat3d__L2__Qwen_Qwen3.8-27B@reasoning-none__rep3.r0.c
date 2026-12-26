#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;

    for (t = 0; t < tsteps; t++) {
        /* First half-step: compute B from A */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double a0 = A[idx];
                    double dip = A[idx + n * n] - 2.0 * a0 + A[idx - n * n];
                    double djp = A[idx + n] - 2.0 * a0 + A[idx - n];
                    double dkp = A[idx + 1] - 2.0 * a0 + A[idx - 1];
                    B[idx] = A[idx] + 0.125 * (dip + djp + dkp);
                }
            }
        }

        /* Second half-step: compute A from B */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double b0 = B[idx];
                    double dip = B[idx + n * n] - 2.0 * b0 + B[idx - n * n];
                    double djp = B[idx + n] - 2.0 * b0 + B[idx - n];
                    double dkp = B[idx + 1] - 2.0 * b0 + B[idx - 1];
                    A[idx] = B[idx] + 0.125 * (dip + djp + dkp);
                }
            }
        }
    }
}
