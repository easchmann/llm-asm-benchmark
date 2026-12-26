#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /* Initialize tmp to zero */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            tmp[i * nj + j] = 0.0;
        }
    }

    /* tmp = alpha * A * B */
    for (long i = 0; i < ni; i++) {
        for (long k = 0; k < nk; k++) {
            double a_ik = alpha * A[i * nk + k];
            for (long j = 0; j < nj; j++) {
                tmp[i * nj + j] += a_ik * B[k * nj + j];
            }
        }
    }

    /* D = beta * D */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nl; j++) {
            D[i * nl + j] *= beta;
        }
    }

    /* D += tmp * C */
    for (long i = 0; i < ni; i++) {
        for (long k = 0; k < nj; k++) {
            double tmp_ik = tmp[i * nj + k];
            for (long j = 0; j < nl; j++) {
                D[i * nl + j] += tmp_ik * C[k * nl + j];
            }
        }
    }
}
