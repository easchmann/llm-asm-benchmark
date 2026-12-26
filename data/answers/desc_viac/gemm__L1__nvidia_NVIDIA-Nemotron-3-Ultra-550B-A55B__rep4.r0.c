#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; ++i) {
        double *Ci = C + i * nj;
        const double *Ai = A + i * nk;

        // Scale row i of C by beta
        if (beta == 0.0) {
            for (long j = 0; j < nj; ++j) {
                Ci[j] = 0.0;
            }
        } else if (beta != 1.0) {
            for (long j = 0; j < nj; ++j) {
                Ci[j] *= beta;
            }
        }

        // Accumulate A[i][k] * B[k][j] for each k
        for (long k = 0; k < nk; ++k) {
            double aik = Ai[k];
            if (aik == 0.0) continue;
            const double *Bk = B + k * nj;
            double alpha_aik = alpha * aik;
            for (long j = 0; j < nj; ++j) {
                Ci[j] += alpha_aik * Bk[j];
            }
        }
    }
}
