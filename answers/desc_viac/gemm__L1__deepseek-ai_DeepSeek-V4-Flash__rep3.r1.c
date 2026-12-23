#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; ++i) {
        double *c_row = C + i * nj;
        for (long j = 0; j < nj; ++j) {
            c_row[j] *= beta;
        }
        
        for (long k = 0; k < nk; ++k) {
            double a_ik = A[i * nk + k];
            if (a_ik != 0.0) {
                const double *b_row = B + k * nj;
                for (long j = 0; j < nj; ++j) {
                    c_row[j] += alpha * a_ik * b_row[j];
                }
            }
        }
    }
}
