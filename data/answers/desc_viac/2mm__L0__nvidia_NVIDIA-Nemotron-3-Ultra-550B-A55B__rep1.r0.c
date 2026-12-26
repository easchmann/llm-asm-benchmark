#include <stddef.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D)
{
    // First matrix multiplication: tmp = alpha * A * B
    // A is ni x nk, B is nk x nj, tmp is ni x nj
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            double sum = 0.0;
            for (long k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = alpha * sum;
        }
    }

    // Second matrix multiplication and update: D = beta * D + tmp * C
    // tmp is ni x nj, C is nj x nl, D is ni x nl
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nl; j++) {
            D[i * nl + j] *= beta;
            double sum = 0.0;
            for (long k = 0; k < nj; k++) {
                sum += tmp[i * nj + k] * C[k * nl + j];
            }
            D[i * nl + j] += sum;
        }
    }
}
