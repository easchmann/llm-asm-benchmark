#include <stddef.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        /* Compute B interior from A */
        for (long i = 1; i < n - 1; i++) {
            double *Arow = A + (size_t)i * n;
            double *Aup  = Arow - n;
            double *Adn  = Arow + n;
            double *Brow = B + (size_t)i * n;
            for (long j = 1; j < n - 1; j++) {
                Brow[j] = 0.2 * (Arow[j] + Arow[j - 1] + Arow[j + 1]
                                 + Adn[j] + Aup[j]);
            }
        }

        /* Compute A interior from B (B interior fully updated in this step) */
        for (long i = 1; i < n - 1; i++) {
            double *Brow = B + (size_t)i * n;
            double *Bup  = Brow - n;
            double *Bdn  = Brow + n;
            double *Arow = A + (size_t)i * n;
            for (long j = 1; j < n - 1; j++) {
                Arow[j] = 0.2 * (Brow[j] + Brow[j - 1] + Brow[j + 1]
                                 + Bdn[j] + Bup[j]);
            }
        }
    }
}
