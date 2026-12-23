#include <stddef.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *restrict C, const double *restrict A, const double *restrict B)
{
    for (long i = 0; i < ni; ++i) {
        /* Scale row i of C by beta */
        for (long j = 0; j < nj; ++j) {
            C[i * nj + j] *= beta;
        }

        /* Add alpha * A[i][k] * B[k][j] for each k */
        for (long k = 0; k < nk; ++k) {
            double aik = A[i * nk + k];
            double alpha_aik = alpha * aik;
            const double *Bk = B + k * nj;
            double *Ci = C + i * nj;

            for (long j = 0; j < nj; ++j) {
                Ci[j] += alpha_aik * Bk[j];
            }
        }
    }
}
