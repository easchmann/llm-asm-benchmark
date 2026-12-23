#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    for (long step = 0; step < tsteps; step++) {
        /* Update interior of B from A */
        for (long i = 1; i < n - 1; i++) {
            long row_offset = i * n;
            for (long j = 1; j < n - 1; j++) {
                long idx = row_offset + j;
                B[idx] = 0.2 * (A[idx] + A[idx - n] + A[idx + n] + A[idx - 1] + A[idx + 1]);
            }
        }

        /* Update interior of A from B */
        for (long i = 1; i < n - 1; i++) {
            long row_offset = i * n;
            for (long j = 1; j < n - 1; j++) {
                long idx = row_offset + j;
                A[idx] = 0.2 * (B[idx] + B[idx - n] + B[idx + n] + B[idx - 1] + B[idx + 1]);
            }
        }
    }
}
