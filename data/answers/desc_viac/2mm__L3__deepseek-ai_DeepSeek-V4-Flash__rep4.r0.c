```c
#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D) {
    // Compute tmp = A * B (ni x nj)
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            double sum = 0.0;
            for (long k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = sum;
        }
    }

    // Scale tmp by alpha
    for (long i = 0; i < ni * nj; i++) {
        tmp[i] *= alpha;
    }

    // Now compute D = alpha * (A*B) * C + beta * D
    // Since tmp now holds alpha * A * B, we compute tmp * C (ni x nl)
    // and add to D scaled by beta.
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nl; j++) {
            double sum = 0.0;
            for (long k = 0; k < nj; k++) {
                sum += tmp[i * nj + k] * C[k * nl + j];
            }
            // Update D: D[i*nl+j] = beta * D[i*nl+j] + sum
            D[i * nl + j] = beta * D[i * nl + j] + sum;
        }
    }
}
