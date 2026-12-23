#include <math.h>

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D) {
    // Compute alpha * (A * B) into tmp
    for (long i = 0; i < ni; i++) {
        long base_A = i * nk;
        long base_tmp = i * nj;
        for (long j = 0; j < nj; j++) {
            double sum = 0.0;
            long base_B = j; // B is column-major access pattern but need to handle stride
            // Actually B is row-major: B[k * nj + j]
            for (long k = 0; k < nk; k++) {
                sum += alpha * A[base_A + k] * B[k * nj + j];
            }
            tmp[base_tmp + j] = sum;
        }
    }

    // D = beta * D + tmp * C
    for (long i = 0; i < ni; i++) {
        long base_D = i * nl;
        long base_tmp = i * nj;
        for (long j = 0; j < nl; j++) {
            double sum = beta * D[base_D + j];
            // sum += sum of tmp[i,k] * C[k,j]
            for (long k = 0; k < nj; k++) {
                sum += tmp[base_tmp + k] * C[k * nl + j];
            }
            D[base_D + j] = sum;
        }
    }
}
