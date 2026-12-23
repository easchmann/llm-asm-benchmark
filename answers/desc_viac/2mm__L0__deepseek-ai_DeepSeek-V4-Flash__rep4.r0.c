#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    // First loop: compute tmp = alpha * A * B
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            double sum = 0.0;
            for (long k = 0; k < nk; k++) {
                sum += alpha * A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = sum;
        }
    }

    // Second loop: D = beta * D + tmp * C
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nl; j++) {
            double sum = D[i * nl + j] * beta;
            for (long k = 0; k < nj; k++) {
                sum += tmp[i * nj + k] * C[k * nl + j];
            }
            D[i * nl + j] = sum;
        }
    }
}
