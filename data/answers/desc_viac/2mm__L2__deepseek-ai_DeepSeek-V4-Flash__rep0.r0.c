#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D) {
    // Compute tmp = alpha * A * B  (ni x nj)
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            double sum = 0.0;
            for (long k = 0; k < nk; ++k) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = alpha * sum;
        }
    }

    // Now compute D = tmp * C + beta * D
    // First compute the product tmp * C into a temporary local array? We can
    // compute directly and update D in place using a temporary accumulator.
    // Since D is updated in place, for each (i,l) we compute the sum over j
    // and then update D[i*nl + l] = sum + beta * D[i*nl + l].
    // We'll use a temporary scalar to accumulate, since we need the old D value.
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
