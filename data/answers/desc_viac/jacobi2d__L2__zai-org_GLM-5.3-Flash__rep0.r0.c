#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long i, j, t;

    for (t = 0; t < tsteps; t++) {
        /* B = stencil of A (interior only) */
        for (i = 1; i <= n - 2; i++) {
            const double *arow  = A + (i    ) * n;
            const double *arowm = A + (i - 1) * n;
            const double *arowp = A + (i + 1) * n;
            double *brow = B + i * n;
            for (j = 1; j <= n - 2; j++) {
                brow[j] = 0.2 * ( arow[j]
                                + arow[j - 1]
                                + arow[j + 1]
                                + arowp[j]
                                + arowm[j] );
            }
        }

        /* A = stencil of B (interior only) */
        for (i = 1; i <= n - 2; i++) {
            const double *brow  = B + (i    ) * n;
            const double *browm = B + (i - 1) * n;
            const double *browp = B + (i + 1) * n;
            double *arow = A + i * n;
            for (j = 1; j <= n - 2; j++) {
                arow[j] = 0.2 * ( brow[j]
                                + brow[j - 1]
                                + brow[j + 1]
                                + browp[j]
                                + browm[j] );
            }
        }
    }
}
