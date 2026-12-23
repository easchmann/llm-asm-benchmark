#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    long i, j, k;

    /* Scale C by beta first, then accumulate alpha * A * B on top of it. */
    for (i = 0; i < ni; i++) {
        double *Crow = C + (size_t)i * (size_t)nj;
        const double *Arow = A + (size_t)i * (size_t)nk;

        if (beta == 0.0) {
            for (j = 0; j < nj; j++)
                Crow[j] = 0.0;
        } else {
            for (j = 0; j < nj; j++)
                Crow[j] *= beta;
        }

        for (k = 0; k < nk; k++) {
            const double a = alpha * Arow[k];
            const double *Brow = B + (size_t)k * (size_t)nj;
            if (a != 0.0) {
                for (j = 0; j < nj; j++)
                    Crow[j] += a * Brow[j];
            }
        }
    }
}
