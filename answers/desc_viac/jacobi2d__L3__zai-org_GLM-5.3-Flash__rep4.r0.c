#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        /* B <- stencil(A): each interior element of B becomes
           0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j]) */
        for (long i = 1; i <= n - 2; ++i) {
            double *arow = A + i * n;
            double *aup  = A + (i - 1) * n;
            double *adn  = A + (i + 1) * n;
            double *brow = B + i * n;
            for (long j = 1; j <= n - 2; ++j) {
                brow[j] = 0.2 * (arow[j] + arow[j - 1] + arow[j + 1]
                                 + aup[j] + adn[j]);
            }
        }

        /* A <- stencil(B): swap roles of A and B */
        for (long i = 1; i <= n - 2; ++i) {
            double *brow = B + i * n;
            double *bup  = B + (i - 1) * n;
            double *bdn  = B + (i + 1) * n;
            double *arow = A + i * n;
            for (long j = 1; j <= n - 2; ++j) {
                arow[j] = 0.2 * (brow[j] + brow[j - 1] + brow[j + 1]
                                 + bup[j] + bdn[j]);
            }
        }
    }
}
