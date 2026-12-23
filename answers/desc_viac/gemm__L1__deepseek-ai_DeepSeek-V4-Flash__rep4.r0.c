```c
#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; ++i) {
        // Scale row i of C by beta
        double* crow = C + i * nj;
        for (long j = 0; j < nj; ++j) {
            crow[j] *= beta;
        }
        // Accumulate alpha * A[i][k] * B[k][j] for each k
        const double* arow = A + i * nk;
        for (long k = 0; k < nk; ++k) {
            const double aik = arow[k];
            if (aik != 0.0) { // optional optimization, correct with any value
                const double* brow = B + k * nj;
                double factor = alpha * aik;
                for (long j = 0; j < nj; ++j) {
                    crow[j] += factor * brow[j];
                }
            }
        }
    }
}
