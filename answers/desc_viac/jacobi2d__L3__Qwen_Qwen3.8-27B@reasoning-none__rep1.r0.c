#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    for (long step = 0; step < tsteps; step++) {
        // First half: read from A, write to B (interior)
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                long idx = i * n + j;
                B[idx] = 0.2 * (A[idx] + A[idx - 1] + A[idx + 1] + A[idx - n] + A[idx + n]);
            }
        }
        // Second half: read from B, write to A (interior)
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                long idx = i * n + j;
                A[idx] = 0.2 * (B[idx] + B[idx - 1] + B[idx + 1] + B[idx - n] + B[idx + n]);
            }
        }
    }
}
