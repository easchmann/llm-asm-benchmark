#include <stddef.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    long i, j, k;

    for (i = 0; i < ni; i++) {
        double *Crow = C + (size_t)i * nj;
        const double *Arow = A + (size_t)i * nk;

        /* Scale the row of C by beta */
        if (beta == 0.0) {
            for (j = 0; j < nj; j++)
                Crow[j] = 0.0;
        } else {
            for (j = 0; j < nj; j++)
                Crow[j] = beta * Crow[j];
        }

        /* Accumulate the row-matrix product */
        for (k = 0; k < nk; k++) {
            const double a = alpha * Arow[k];
            const double *Brow = B + (size_t)k * nj;

            if (a == 0.0)
                continue;

            for (j = 0; j < nj; j++)
                Crow[j] += a * Brow[j];
        }
    }
}
