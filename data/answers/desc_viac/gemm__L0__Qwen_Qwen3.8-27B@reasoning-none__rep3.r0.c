#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    long i, j, k;

    /* Scale C by beta */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            C[i * nj + j] *= beta;
        }
    }

    /* C += alpha * A * B */
    for (i = 0; i < ni; i++) {
        for (k = 0; k < nk; k++) {
            double a = alpha * A[i * nk + k];
            if (a == 0.0) continue;
            for (j = 0; j < nj; j++) {
                C[i * nj + j] += a * B[k * nj + j];
            }
        }
    }
}
