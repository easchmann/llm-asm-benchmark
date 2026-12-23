#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D) {
    // tmp = alpha * A * B
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            tmp[i * nj + j] = 0.0;
            for (long k = 0; k < nk; k++) {
                tmp[i * nj + j] += alpha * A[i * nk + k] * B[k * nj + j];
            }
        }
    }

    // D = beta * D + tmp * C
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nl; j++) {
            D[i * nl + j] *= beta;
            for (long k = 0; k < nj; k++) {
                D[i * nl + j] += tmp[i * nj + k] * C[k * nl + j];
            }
        }
    }
}
