#include <stddef.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long i, j, t;

    for (t = 0; t < tsteps; ++t) {
        /* Update B from A */
        for (i = 1; i <= n - 2; ++i) {
            double *arow = A + (size_t)i * (size_t)n;
            double *brow = B + (size_t)i * (size_t)n;
            for (j = 1; j <= n - 2; ++j) {
                brow[j] = 0.2 * (arow[j]
                               + arow[j - 1]
                               + arow[j + 1]
                               + arow[j - n]
                               + arow[j + n]);
            }
        }

        /* Update A from B */
        for (i = 1; i <= n - 2; ++i) {
            double *brow = B + (size_t)i * (size_t)n;
            double *arow = A + (size_t)i * (size_t)n;
            for (j = 1; j <= n - 2; ++j) {
                arow[j] = 0.2 * (brow[j]
                               + brow[j - 1]
                               + brow[j + 1]
                               + brow[j - n]
                               + brow[j + n]);
            }
        }
    }
}
