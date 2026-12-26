#include <stddef.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    if (tsteps < 1 || n < 3)
        return;

    for (long t = 0; t < tsteps; ++t) {
        /* B = stencil(A) on interior points */
        for (long i = 1; i <= n - 2; ++i) {
            double *row     = A + (size_t)i * n;
            double *row_up  = A + (size_t)(i - 1) * n;
            double *row_dn  = A + (size_t)(i + 1) * n;
            double *brow    = B + (size_t)i * n;
            for (long j = 1; j <= n - 2; ++j) {
                brow[j] = 0.2 * (row[j] + row[j - 1] + row[j + 1]
                                 + row_dn[j] + row_up[j]);
            }
        }

        /* A = stencil(B) on interior points */
        for (long i = 1; i <= n - 2; ++i) {
            double *row     = B + (size_t)i * n;
            double *row_up  = B + (size_t)(i - 1) * n;
            double *row_dn  = B + (size_t)(i + 1) * n;
            double *arow    = A + (size_t)i * n;
            for (long j = 1; j <= n - 2; ++j) {
                arow[j] = 0.2 * (row[j] + row[j - 1] + row[j + 1]
                                 + row_dn[j] + row_up[j]);
            }
        }
    }
}
