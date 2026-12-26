#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    long i, j, k;

    if (alpha == 0.0) {
        /* C = beta * C */
        if (beta == 0.0) {
            for (i = 0; i < ni; i++) {
                double *Crow = C + (size_t)i * (size_t)nj;
                for (j = 0; j < nj; j++)
                    Crow[j] = 0.0;
            }
        } else {
            for (i = 0; i < ni; i++) {
                double *Crow = C + (size_t)i * (size_t)nj;
                for (j = 0; j < nj; j++)
                    Crow[j] = beta * Crow[j];
            }
        }
        return;
    }

    if (beta == 0.0) {
        /* C = alpha * A * B (initial values of C ignored) */
        for (i = 0; i < ni; i++) {
            double *Crow = C + (size_t)i * (size_t)nj;
            const double *Arow = A + (size_t)i * (size_t)nk;
            for (j = 0; j < nj; j++)
                Crow[j] = 0.0;
            for (k = 0; k < nk; k++) {
                const double a = Arow[k];
                const double *Brow = B + (size_t)k * (size_t)nj;
                for (j = 0; j < nj; j++)
                    Crow[j] += a * Brow[j];
            }
            for (j = 0; j < nj; j++)
                Crow[j] = alpha * Crow[j];
        }
    } else {
        /* C = alpha * A * B + beta * C */
        for (i = 0; i < ni; i++) {
            double *Crow = C + (size_t)i * (size_t)nj;
            const double *Arow = A + (size_t)i * (size_t)nk;
            for (j = 0; j < nj; j++)
                Crow[j] = beta * Crow[j];
            for (k = 0; k < nk; k++) {
                const double a = Arow[k];
                const double *Brow = B + (size_t)k * (size_t)nj;
                for (j = 0; j < nj; j++)
                    Crow[j] += alpha * a * Brow[j];
            }
        }
    }
}
