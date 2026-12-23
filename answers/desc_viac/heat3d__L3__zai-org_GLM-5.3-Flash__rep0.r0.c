#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    const double c = 0.125;
    const long nn = n * n;

    for (long t = 0; t < tsteps; ++t) {
        /* B = A + 0.125 * (second differences of A) */
        for (long i = 1; i <= n - 2; ++i) {
            const long ib = i * nn;
            const long im = ib - nn;
            const long ip = ib + nn;
            for (long j = 1; j <= n - 2; ++j) {
                const long jb = ib + j * n;
                const long jm = jb - n;
                const long jp = jb + n;
                for (long k = 1; k <= n - 2; ++k) {
                    B[jb + k] = A[jb + k]
                        + c * (A[im + j * n + k] + A[ip + j * n + k]
                             + A[jm + k]        + A[jp + k]
                             + A[jb + k - 1]    + A[jb + k + 1]
                             - 6.0 * A[jb + k]);
                }
            }
        }

        /* A = B + 0.125 * (second differences of B) */
        for (long i = 1; i <= n - 2; ++i) {
            const long ib = i * nn;
            const long im = ib - nn;
            const long ip = ib + nn;
            for (long j = 1; j <= n - 2; ++j) {
                const long jb = ib + j * n;
                const long jm = jb - n;
                const long jp = jb + n;
                for (long k = 1; k <= n - 2; ++k) {
                    A[jb + k] = B[jb + k]
                        + c * (B[im + j * n + k] + B[ip + j * n + k]
                             + B[jm + k]        + B[jp + k]
                             + B[jb + k - 1]    + B[jb + k + 1]
                             - 6.0 * B[jb + k]);
                }
            }
        }
    }
}
