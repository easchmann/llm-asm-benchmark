#include <stddef.h>

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; i++) {
        double *Ci = C + i * nj;
        const double *Ai = A + i * nk;

        if (beta == 1.0) {
            /* C *= 1 is a no-op */
        } else if (beta == 0.0) {
            for (long j = 0; j < nj; j++)
                Ci[j] = 0.0;
        } else {
            for (long j = 0; j < nj; j++)
                Ci[j] *= beta;
        }

        for (long k = 0; k < nk; k++) {
            double aik = Ai[k];
            if (aik == 0.0)
                continue;
            double alpha_aik = alpha * aik;
            const double *Bk = B + k * nj;
            for (long j = 0; j < nj; j++)
                Ci[j] += alpha_aik * Bk[j];
        }
    }
}
