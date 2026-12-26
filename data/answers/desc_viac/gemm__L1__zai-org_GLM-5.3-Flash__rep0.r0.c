#include <stddef.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    if (ni <= 0 || nj <= 0) {
        return;
    }

    /* Scale C by beta */
    for (long i = 0; i < ni; i++) {
        double *Crow = C + (size_t)i * (size_t)nj;
        for (long j = 0; j < nj; j++) {
            Crow[j] *= beta;
        }
    }

    /* Accumulate alpha * A[i][k] * B[k][j] into C */
    for (long i = 0; i < ni; i++) {
        const double *Arow = A + (size_t)i * (size_t)nk;
        double *Crow = C + (size_t)i * (size_t)nj;
        for (long k = 0; k < nk; k++) {
            const double a = alpha * Arow[k];
            if (a == 0.0) {
                continue;
            }
            const double *Brow = B + (size_t)k * (size_t)nj;
            for (long j = 0; j < nj; j++) {
                Crow[j] += a * Brow[j];
            }
        }
    }
}
