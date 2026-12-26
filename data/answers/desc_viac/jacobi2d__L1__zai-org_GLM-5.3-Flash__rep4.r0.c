#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long i, j, t;

    for (t = 0; t < tsteps; t++) {
        /* B <- stencil(A) */
        for (i = 1; i < n - 1; i++) {
            double *arow = A + i * n;
            double *arow_up = arow - n;
            double *arow_dn = arow + n;
            double *brow = B + i * n;
            for (j = 1; j < n - 1; j++) {
                brow[j] = 0.2 * (arow[j] + arow[j - 1] + arow[j + 1]
                                 + arow_dn[j] + arow_up[j]);
            }
        }

        /* A <- stencil(B) */
        for (i = 1; i < n - 1; i++) {
            double *brow = B + i * n;
            double *brow_up = brow - n;
            double *brow_dn = brow + n;
            double *arow = A + i * n;
            for (j = 1; j < n - 1; j++) {
                arow[j] = 0.2 * (brow[j] + brow[j - 1] + brow[j + 1]
                                 + brow_dn[j] + brow_up[j]);
            }
        }
    }
}
