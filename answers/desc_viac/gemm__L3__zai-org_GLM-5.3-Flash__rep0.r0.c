#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    long i, j, k;

    if (alpha == 0.0 && beta == 0.0) {
        for (i = 0; i < ni; i++) {
            double *Crow = C + (size_t)i * (size_t)nj;
            for (j = 0; j < nj; j++)
                Crow[j] = 0.0;
        }
        return;
    }

    /* Scale C by beta first. If beta is zero, C must be overwritten
       (not multiplied), in case it contains NaN or Inf. */
    if (beta == 0.0) {
        for (i = 0; i < ni; i++) {
            double *Crow = C + (size_t)i * (size_t)nj;
            for (j = 0; j < nj; j++)
                Crow[j] = 0.0;
        }
    } else if (beta != 1.0) {
        for (i = 0; i < ni; i++) {
            double *Crow = C + (size_t)i * (size_t)nj;
            for (j = 0; j < nj; j++)
                Crow[j] *= beta;
        }
    }

    /* Compute C += alpha * A * B using the i-k-j loop order, which
       accesses all arrays with unit stride in the innermost loop. */
    if (alpha == 0.0)
        return;

    if (alpha == 1.0) {
        for (i = 0; i < ni; i++) {
            const double *Arow = A + (size_t)i * (size_t)nk;
            double *Crow = C + (size_t)i * (size_t)nj;
            for (k = 0; k < nk; k++) {
                const double aik = Arow[k];
                if (aik != 0.0) {
                    const double *Brow = B + (size_t)k * (size_t)nj;
                    for (j = 0; j < nj; j++)
                        Crow[j] += aik * Brow[j];
                }
            }
        }
    } else {
        for (i = 0; i < ni; i++) {
            const double *Arow = A + (size_t)i * (size_t)nk;
            double *Crow = C + (size_t)i * (size_t)nj;
            for (k = 0; k < nk; k++) {
                const double aik = alpha * Arow[k];
                if (aik != 0.0) {
                    const double *Brow = B + (size_t)k * (size_t)nj;
                    for (j = 0; j < nj; j++)
                        Crow[j] += aik * Brow[j];
                }
            }
        }
    }
}
