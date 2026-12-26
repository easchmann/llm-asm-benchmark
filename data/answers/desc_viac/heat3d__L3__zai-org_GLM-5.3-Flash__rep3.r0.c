#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    const double c = 0.125;

    for (long t = 0; t < tsteps; ++t) {
        /* Update B from A */
        for (long i = 1; i <= n - 2; ++i) {
            const long in = i * n;
            for (long j = 1; j <= n - 2; ++j) {
                const long ijn = (in + j) * n;
                for (long k = 1; k <= n - 2; ++k) {
                    const long idx = ijn + k;
                    B[idx] = A[idx]
                           + c * (A[idx - n * n] + A[idx + n * n]
                                + A[idx - n]     + A[idx + n]
                                + A[idx - 1]     + A[idx + 1]
                                - 6.0 * A[idx]);
                }
            }
        }

        /* Update A from B */
        for (long i = 1; i <= n - 2; ++i) {
            const long in = i * n;
            for (long j = 1; j <= n - 2; ++j) {
                const long ijn = (in + j) * n;
                for (long k = 1; k <= n - 2; ++k) {
                    const long idx = ijn + k;
                    A[idx] = B[idx]
                           + c * (B[idx - n * n] + B[idx + n * n]
                                + B[idx - n]     + B[idx + n]
                                + B[idx - 1]     + B[idx + 1]
                                - 6.0 * B[idx]);
                }
            }
        }
    }
}
