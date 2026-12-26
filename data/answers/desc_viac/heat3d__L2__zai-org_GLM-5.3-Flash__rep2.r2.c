#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    const double c0 = 0.125;   /* coefficient of each of the 6 neighbors */
    const double c1 = -0.75;   /* center: 1 + 0.125 * 3 * (-2) = -0.75 */
    const long plane = n * n;

    for (long t = 0; t < tsteps; ++t) {
        /* B = A + 0.125 * (D_i A + D_j A + D_k A) on interior points */
        for (long i = 1; i <= n - 2; ++i) {
            const double *ap = A + i * plane;
            double *bp = B + i * plane;
            for (long j = 1; j <= n - 2; ++j) {
                const long base = j * n;
                const long rowm = base - n;
                const long rowp = base + n;
                for (long k = 1; k <= n - 2; ++k) {
                    bp[base + k] = c0 * (ap[rowp + k] + ap[rowm + k]
                                       + ap[base + k + 1] + ap[base + k - 1]
                                       + ap[plane + base + k] + ap[-plane + base + k])
                                 + c1 * ap[base + k];
                }
            }
        }

        /* A = B + 0.125 * (D_i B + D_j B + D_k B) on interior points */
        for (long i = 1; i <= n - 2; ++i) {
            const double *bp = B + i * plane;
            double *ap = A + i * plane;
            for (long j = 1; j <= n - 2; ++j) {
                const long base = j * n;
                const long rowm = base - n;
                const long rowp = base + n;
                for (long k = 1; k <= n - 2; ++k) {
                    ap[base + k] = c0 * (bp[rowp + k] + bp[rowm + k]
                                       + bp[base + k + 1] + bp[base + k - 1]
                                       + bp[plane + base + k] + bp[-plane + base + k])
                                 + c1 * bp[base + k];
                }
            }
        }
    }
}
