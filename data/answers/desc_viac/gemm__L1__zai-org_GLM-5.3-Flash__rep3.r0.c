#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    long i, j, k;

    /* Scale existing values of C by beta */
    for (i = 0; i < ni; i++) {
        double *Crow = C + (size_t)i * (size_t)nj;
        for (j = 0; j < nj; j++) {
            Crow[j] *= beta;
        }
    }

    /* Accumulate alpha * A * B into C */
    for (i = 0; i < ni; i++) {
        const double *Arow = A + (size_t)i * (size_t)nk;
        double *Crow = C + (size_t)i * (size_t)nj;

        for (k = 0; k < nk; k++) {
            const double a = alpha * Arow[k];
            if (a == 0.0) {
                /* Skip zero contributions entirely */
                continue;
            }
            const double *Brow = B + (size_t)k * (size_t)nj;
            for (j = 0; j < nj; j++) {
                Crow[j] += a * Brow[j];
            }
        }
    }
}
