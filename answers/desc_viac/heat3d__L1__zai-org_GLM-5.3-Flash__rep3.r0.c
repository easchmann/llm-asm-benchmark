#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    const double c = 0.125;

    for (long t = 0; t < tsteps; t++) {
        /* B <- stencil(A) */
        for (long i = 1; i <= n - 2; i++) {
            const double *am = &A[((i - 1) * n) * n];
            const double *a0 = &A[(i * n) * n];
            const double *ap = &A[((i + 1) * n) * n];
            double *bo = &B[(i * n) * n];

            for (long j = 1; j <= n - 2; j++) {
                const double *amp = &am[j * n];
                const double *a0p = &a0[j * n];
                const double *app = &ap[j * n];
                double *bop = &bo[j * n];

                for (long k = 1; k <= n - 2; k++) {
                    double ai = a0p[k];

                    bop[k] = ai
                        + c * (app[k] - 2.0 * ai + amp[k])
                        + c * (a0p[k + n] - 2.0 * ai + a0p[k - n])
                        + c * (a0p[k + 1] - 2.0 * ai + a0p[k - 1]);
                }
            }
        }

        /* A <- stencil(B) */
        for (long i = 1; i <= n - 2; i++) {
            const double *bm = &B[((i - 1) * n) * n];
            const double *b0 = &B[(i * n) * n];
            const double *bp = &B[((i + 1) * n) * n];
            double *ao = &A[(i * n) * n];

            for (long j = 1; j <= n - 2; j++) {
                const double *bmp = &bm[j * n];
                const double *b0p = &b0[j * n];
                const double *bpp = &bp[j * n];
                double *aop = &ao[j * n];

                for (long k = 1; k <= n - 2; k++) {
                    double bi = b0p[k];

                    aop[k] = bi
                        + c * (bpp[k] - 2.0 * bi + bmp[k])
                        + c * (b0p[k + n] - 2.0 * bi + b0p[k - n])
                        + c * (b0p[k + 1] - 2.0 * bi + b0p[k - 1]);
                }
            }
        }
    }
}
