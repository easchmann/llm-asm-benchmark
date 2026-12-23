#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    long i, j, k;

    /* Scale existing values of C by beta */
    for (i = 0; i < ni; i++) {
        double *Crow = C + (long)i * nj;
        for (j = 0; j < nj; j++) {
            Crow[j] *= beta;
        }
    }

    /* Accumulate alpha * A * B into C */
    for (i = 0; i < ni; i++) {
        const double *Arow = A + (long)i * nk;
        double *Crow = C + (long)i * nj;

        for (k = 0; k < nk; k++) {
            const double a = alpha * Arow[k];
            if (a == 0.0) {
                /* Skip zero contributions entirely */
                continue;
            }
            const double *Brow = B + (long)k * nj;
            for (j = 0; j < nj; j++) {
                Crow[j] += a * Brow[j];
            }
        }
    }
}
