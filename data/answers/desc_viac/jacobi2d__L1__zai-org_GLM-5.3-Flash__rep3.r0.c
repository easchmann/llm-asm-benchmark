#include <stddef.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    if (tsteps < 1)
        return;

    for (long t = 0; t < tsteps; ++t) {
        /* B[i][j] <- 0.2 * (A[i][j] + neighbors in A) */
        for (long i = 1; i <= n - 2; ++i) {
            for (long j = 1; j <= n - 2; ++j) {
                double *a = A + (size_t)i * n + j;
                double *b = B + (size_t)i * n + j;
                b[0] = 0.2 * (a[0]
                    + a[-1]
                    + a[1]
                    + a[(size_t)n]
                    + a[-(size_t)n]);
            }
        }

        /* A[i][j] <- 0.2 * (B[i][j] + neighbors in B) */
        for (long i = 1; i <= n - 2; ++i) {
            for (long j = 1; j <= n - 2; ++j) {
                double *b = B + (size_t)i * n + j;
                double *a = A + (size_t)i * n + j;
                a[0] = 0.2 * (b[0]
                    + b[-1]
                    + b[1]
                    + b[(size_t)n]
                    + b[-(size_t)n]);
            }
        }
    }
}
