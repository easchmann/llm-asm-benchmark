#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    if (n < 3 || tsteps < 1)
        return;

    for (long t = 0; t < tsteps; t++) {
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                const double *ac = A + ((i * n + j) * n);
                const double *am = A + (((i - 1) * n + j) * n);
                const double *ap = A + (((i + 1) * n + j) * n);
                const double *aj = A + ((i * n + (j - 1)) * n);
                const double *ajp = A + ((i * n + (j + 1)) * n);
                double *bc = B + ((i * n + j) * n);
                for (long k = 1; k < n - 1; k++) {
                    double c = ac[k];
                    bc[k] = 0.125 * (ap[k] - 2.0 * c + am[k])
                          + 0.125 * (ajp[k] - 2.0 * c + aj[k])
                          + 0.125 * (ac[k + 1] - 2.0 * c + ac[k - 1])
                          + c;
                }
            }
        }

        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                const double *bc = B + ((i * n + j) * n);
                const double *bm = B + (((i - 1) * n + j) * n);
                const double *bp = B + (((i + 1) * n + j) * n);
                const double *bj = B + ((i * n + (j - 1)) * n);
                const double *bjp = B + ((i * n + (j + 1)) * n);
                double *ac = A + ((i * n + j) * n);
                for (long k = 1; k < n - 1; k++) {
                    double c = bc[k];
                    ac[k] = 0.125 * (bp[k] - 2.0 * c + bm[k])
                          + 0.125 * (bjp[k] - 2.0 * c + bj[k])
                          + 0.125 * (bc[k + 1] - 2.0 * c + bc[k - 1])
                          + c;
                }
            }
        }
    }
}
