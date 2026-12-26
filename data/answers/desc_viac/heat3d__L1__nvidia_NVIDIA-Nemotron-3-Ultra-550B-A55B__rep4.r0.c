#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    for (long step = 0; step < tsteps; step++) {
        /* Update B from A */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                for (long k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double center = A[idx];
                    double front  = A[idx + n * n];
                    double back   = A[idx - n * n];
                    double up     = A[idx + n];
                    double down   = A[idx - n];
                    double right  = A[idx + 1];
                    double left   = A[idx - 1];

                    B[idx] = center
                           + 0.125 * (front - 2.0 * center + back)
                           + 0.125 * (up    - 2.0 * center + down)
                           + 0.125 * (right - 2.0 * center + left);
                }
            }
        }

        /* Update A from B */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                for (long k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double center = B[idx];
                    double front  = B[idx + n * n];
                    double back   = B[idx - n * n];
                    double up     = B[idx + n];
                    double down   = B[idx - n];
                    double right  = B[idx + 1];
                    double left   = B[idx - 1];

                    A[idx] = center
                           + 0.125 * (front - 2.0 * center + back)
                           + 0.125 * (up    - 2.0 * center + down)
                           + 0.125 * (right - 2.0 * center + left);
                }
            }
        }
    }
}
