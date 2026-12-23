```c
#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    // Compute tmp = alpha * A * B
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            double sum = 0.0;
            for (long k = 0; k < nk; ++k) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = alpha * sum;
        }
    }
    
    // Compute D = beta * D + tmp * C
    for (long i = 0; i < ni; ++i) {
        for (long l = 0; l < nl; ++l) {
            double sum = 0.0;
            for (long j = 0; j < nj; ++j) {
                sum += tmp[i * nj + j] * C[j * nl + l];
            }
            // Update D with scaling of original D
            D[i * nl + l] = beta * D[i * nl + l] + sum;
        }
    }
    // tmp contents are not checked, so no need to clean up
}
