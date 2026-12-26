#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    long i, j, k;

    if (alpha == 0.0) {
        if (beta == 1.0) {
            return;
        }
        for (i = 0; i < ni; i++) {
            double *Crow = C + (size_t)i * (size_t)nj;
            if (beta == 0.0) {
                for (j = 0; j < nj; j++) {
                    Crow[j] = 0.0;
                }
            } else {
                for (j = 0; j < nj; j++) {
                    Crow[j] *= beta;
                }
            }
        }
        return;
    }

    /* Loop order i, k, j keeps accesses to B and C sequential.
       Each row of C starts from beta * original value. */
    for (i = 0; i < ni; i++) {
        double *Crow = C + (size_t)i * (size_t)nj;
        const double *Arow = A + (size_t)i * (size_t)nk;

        if (beta == 0.0) {
            for (j = 0; j < nj; j++) {
                Crow[j] = 0.0;
            }
        } else if (beta != 1.0) {
            for (j = 0; j < nj; j++) {
                Crow[j] *= beta;
            }
        }

        for (k = 0; k < nk; k++) {
            const double a = Arow[k];
            if (a != 0.0) {
                const double *Brow = B + (size_t)k * (size_t)nj;
                for (j = 0; j < nj; j++) {
                    Crow[j] += alpha * a * Brow[j];
                }
            }
        }
    }
}
