#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /* Initialize tmp to zero */
    for (long i = 0; i < ni * nj; ++i) {
        tmp[i] = 0.0;
    }

    /* tmp = alpha * A * B  (ni x nj) */
    for (long i = 0; i < ni; ++i) {
        for (long k = 0; k < nk; ++k) {
            double a = A[i * nk + k] * alpha;
            for (long j = 0; j < nj; ++j) {
                tmp[i * nj + j] += a * B[k * nj + j];
            }
        }
    }

    /* Scale D by beta */
    for (long i = 0; i < ni * nl; ++i) {
        D[i] *= beta;
    }

    /* D += tmp * C  (ni x nl) */
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            double t = tmp[i * nj + j];
            for (long l = 0; l < nl; ++l) {
                D[i * nl + l] += t * C[j * nl + l];
            }
        }
    }
}
