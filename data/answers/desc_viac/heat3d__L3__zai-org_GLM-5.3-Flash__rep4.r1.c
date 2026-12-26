#include <stddef.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    long t, i, j, k;
    const long n2 = n * n;

    for (t = 0; t < tsteps; ++t) {
        /* A -> B */
        for (i = 1; i <= n - 2; ++i) {
            for (j = 1; j <= n - 2; ++j) {
                for (k = 1; k <= n - 2; ++k) {
                    long idx = (i * n + j) * n + k;
                    double c = A[idx];
                    double diff =
                        A[idx - 1] - 2.0 * c + A[idx + 1] +
                        A[idx - n] - 2.0 * c + A[idx + n] +
                        A[idx - n2] - 2.0 * c + A[idx + n2];
                    B[idx] = c + 0.125 * diff;
                }
            }
        }
        /* B -> A */
        for (i = 1; i <= n - 2; ++i) {
            for (j = 1; j <= n - 2; ++j) {
                for (k = 1; k <= n - 2; ++k) {
                    long idx = (i * n + j) * n + k;
                    double c = B[idx];
                    double diff =
                        B[idx - 1] - 2.0 * c + B[idx + 1] +
                        B[idx - n] - 2.0 * c + B[idx + n] +
                        B[idx - n2] - 2.0 * c + B[idx + n2];
                    A[idx] = c + 0.125 * diff;
                }
            }
        }
    }
}
