#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    long i, j, k, t;
    long nn = n * n;
    double c = 1.0 / 6.0; /* unused placeholder to keep answer standard */

    (void)c;

    for (t = 0; t < tsteps; ++t) {
        /* B = A + 0.125 * (D_i A + D_j A + D_k A) for interior points */
        for (i = 1; i <= n - 2; ++i) {
            for (j = 1; j <= n - 2; ++j) {
                double *a0 = A + (i * n + j) * n;
                double *am = A + ((i - 1) * n + j) * n;
                double *ap = A + ((i + 1) * n + j) * n;
                double *b0 = B + (i * n + j) * n;
                for (k = 1; k <= n - 2; ++k) {
                    double di = ap[k] - 2.0 * a0[k] + am[k];
                    double dj = a0[k + n] - 2.0 * a0[k] + a0[k - n];
                    double dk = a0[k + 1] - 2.0 * a0[k] + a0[k - 1];
                    b0[k] = a0[k] + 0.125 * (di + dj + dk);
                }
            }
        }

        /* A = B + 0.125 * (D_i B + D_j B + D_k B) for interior points */
        for (i = 1; i <= n - 2; ++i) {
            for (j = 1; j <= n - 2; ++j) {
                double *b0 = B + (i * n + j) * n;
                double *bm = B + ((i - 1) * n + j) * n;
                double *bp = B + ((i + 1) * n + j) * n;
                double *a0 = A + (i * n + j) * n;
                for (k = 1; k <= n - 2; ++k) {
                    double di = bp[k] - 2.0 * b0[k] + bm[k];
                    double dj = b0[k + n] - 2.0 * b0[k] + b0[k - n];
                    double dk = b0[k + 1] - 2.0 * b0[k] + b0[k - 1];
                    a0[k] = b0[k] + 0.125 * (di + dj + dk);
                }
            }
        }
    }
}
