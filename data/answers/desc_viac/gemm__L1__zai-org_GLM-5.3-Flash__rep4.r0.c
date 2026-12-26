#include <stddef.h>

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    long i, j, k;

    for (i = 0; i < ni; i++) {
        double *Crow = C + (size_t)i * (size_t)nj;
        const double *Arow = A + (size_t)i * (size_t)nk;

        /* Scale the existing values of row i of C by beta. */
        for (j = 0; j < nj; j++) {
            Crow[j] *= beta;
        }

        /* Accumulate alpha * A[i][k] * B[k][j] into row i of C. */
        for (k = 0; k < nk; k++) {
            const double a = alpha * Arow[k];
            if (a == 0.0) {
                continue;
            }
            const double *Brow = B + (size_t)k * (size_t)nj;
            for (j = 0; j < nj; j++) {
                Crow[j] += a * Brow[j];
            }
        }
    }
}
