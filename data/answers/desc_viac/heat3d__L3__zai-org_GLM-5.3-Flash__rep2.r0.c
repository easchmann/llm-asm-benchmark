#include <stddef.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        /* Propagate A -> B */
        for (long i = 1; i <= n - 2; ++i) {
            for (long j = 1; j <= n - 2; ++j) {
                const double *am2 = A + ((i - 1) * n + (j - 1)) * n;
                const double *am1 = A + (i * n + (j - 1)) * n;
                const double *a00 = A + (i * n + j) * n;
                const double *ap1 = A + (i * n + (j + 1)) * n;
                const double *ap2 = A + ((i + 1) * n + (j + 1)) * n;
                double *b = B + (i * n + j) * n;
                for (long k = 1; k <= n - 2; ++k) {
                    b[k] = a00[k]
                         + 0.125 * (a00[k - 1] - 2.0 * a00[k] + a00[k + 1])
                         + 0.125 * (am1[k]   - 2.0 * a00[k] + ap1[k])
                         + 0.125 * (am2[k]   - 2.0 * a00[k] + ap2[k]);
                }
            }
        }
        /* Propagate B -> A */
        for (long i = 1; i <= n - 2; ++i) {
            for (long j = 1; j <= n - 2; ++j) {
                const double *bm1 = B + ((i - 1) * n + (j - 1)) * n;
                const double *bm0 = B + ((i - 1) * n + j) * n;
                const double *bp1 = B + ((i - 1) * n + (j + 1)) * n;
                const double *b00 = B + (i * n + j) * n;
                const double *b01 = B + (i * n + (j - 1)) * n;
                const double *b02 = B + (i * n + (j + 1)) * n;
                const double *b21 = B + ((i + 1) * n + (j - 1)) * n;
                const double *b22 = B + ((i + 1) * n + j) * n;
                const double *b23 = B + ((i + 1) * n + (j + 1)) * n;
                double *a = A + (i * n + j) * n;
                for (long k = 1; k <= n - 2; ++k) {
                    a[k] = 0.125 * (b00[k - 1] - 2.0 * b00[k] + b00[k + 1])
                         + 0.125 * (b01[k] - 2.0 * b02[k] + b02[k + 1])
                         + 0.125 * (b21[k] - 2.0 * b22[k] + b23[k + 1])
                         + 0.125 * (bm1[k] - 2.0 * bm0[k] + bp1[k])
                         + b00[k];
                }
            }
        }
    }
}
