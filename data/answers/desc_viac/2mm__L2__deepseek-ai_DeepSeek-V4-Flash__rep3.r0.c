#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D) {
    // Compute tmp = alpha * A * B, where A is ni x nk, B is nk x nj, tmp is ni x nj
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            double sum = 0.0;
            for (long k = 0; k < nk; ++k) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = alpha * sum;
        }
    }
    
    // Compute D = tmp * C + beta * D, where tmp is ni x nj, C is nj x nl, D is ni x nl
    for (long i = 0; i < ni; ++i) {
        for (long l = 0; l < nl; ++l) {
            double sum = 0.0;
            for (long j = 0; j < nj; ++j) {
                sum += tmp[i * nj + j] * C[j * nl + l];
            }
            D[i * nl + l] = sum + beta * D[i * nl + l];
        }
    }
}
