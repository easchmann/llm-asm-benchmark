#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        /* Update B from A: interior stencil average */
        for (long i = 1; i <= n - 2; i++) {
            const double *arow = A + i * n;
            double *brow = B + i * n;
            for (long j = 1; j <= n - 2; j++) {
                brow[j] = 0.2 * (arow[j]
                                 + arow[j - 1]
                                 + arow[j + 1]
                                 + arow[j - n]
                                 + arow[j + n]);
            }
        }

        /* Update A from B: interior stencil average */
        for (long i = 1; i <= n - 2; i++) {
            const double *brow = B + i * n;
            double *arow = A + i * n;
            for (long j = 1; j <= n - 2; j++) {
                arow[j] = 0.2 * (brow[j]
                                 + brow[j - 1]
                                 + brow[j + 1]
                                 + brow[j - n]
                                 + brow[j + n]);
            }
        }
    }
}
