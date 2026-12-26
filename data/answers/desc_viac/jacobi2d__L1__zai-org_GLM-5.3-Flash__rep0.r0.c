#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    double * restrict a = A;
    double * restrict b = B;

    for (long t = 0; t < tsteps; ++t) {
        /* B <- stencil applied to A */
        for (long i = 1; i <= n - 2; ++i) {
            const double * restrict arow_up = a + (i - 1) * n;
            const double * restrict arow_mid = a + i * n;
            const double * restrict arow_dn = a + (i + 1) * n;
            double * restrict brow = b + i * n;
            for (long j = 1; j <= n - 2; ++j) {
                brow[j] = 0.2 * (arow_mid[j] + arow_mid[j - 1] +
                                 arow_mid[j + 1] + arow_dn[j] +
                                 arow_up[j]);
            }
        }

        /* A <- stencil applied to B */
        for (long i = 1; i <= n - 2; ++i) {
            const double * restrict brow_up = b + (i - 1) * n;
            const double * restrict brow_mid = b + i * n;
            const double * restrict brow_dn = b + (i + 1) * n;
            double * restrict arow = a + i * n;
            for (long j = 1; j <= n - 2; ++j) {
                arow[j] = 0.2 * (brow_mid[j] + brow_mid[j - 1] +
                                 brow_mid[j + 1] + brow_dn[j] +
                                 brow_up[j]);
            }
        }
    }
}
