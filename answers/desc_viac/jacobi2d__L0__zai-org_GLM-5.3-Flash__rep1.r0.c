#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    for (long t = 0; t < tsteps; t++) {
        /* B = stencil(A) */
        for (long i = 1; i < n - 1; i++) {
            double *arow  = A + i * n;
            double *aur   = A + (i - 1) * n;
            double *adr   = A + (i + 1) * n;
            double *brow  = B + i * n;
            for (long j = 1; j < n - 1; j++)
                brow[j] = 0.2 * (arow[j] + arow[j - 1] + arow[j + 1]
                                 + adr[j] + aur[j]);
        }
        /* A = stencil(B) */
        for (long i = 1; i < n - 1; i++) {
            double *brow  = B + i * n;
            double *bur   = B + (i - 1) * n;
            double *bdr   = B + (i + 1) * n;
            double *arow  = A + i * n;
            for (long j = 1; j < n - 1; j++)
                arow[j] = 0.2 * (brow[j] + brow[j - 1] + brow[j + 1]
                                 + bdr[j] + bur[j]);
        }
    }
}
