#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    long i, j, k;

    /* Scale C by beta first: C = beta * C (only if beta != 1) */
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

    if (alpha == 0.0) {
        /* Nothing more to do */
        return;
    }

    /* C += alpha * A * B, with i-k-j loop order so that the innermost
       loop streams through a contiguous row of B and updates a
       contiguous row of C (row-major layout). */
    for (i = 0; i < ni; i++) {
        double *Crow = C + (size_t)i * (size_t)nj;
        const double *Arow = A + (size_t)i * (size_t)nk;
        for (k = 0; k < nk; k++) {
            double a = alpha * Arow[k];
            if (a != 0.0) {
                const double *Brow = B + (size_t)k * (size_t)nj;
                for (j = 0; j < nj; j++)
                    Crow[j] += a * Brow[j];
            }
        }
    }
}
