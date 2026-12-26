#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D) {
    // First loop: tmp[i * nj + j] = alpha * sum_k A[i * nk + k] * B[k * nj + j]
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            double sum = 0.0;
            const double *a_row = A + i * nk;
            const double *b_col = B + j; // B[k*nj + j], column j
            for (long k = 0; k < nk; k++) {
                sum += a_row[k] * b_col[k * nj];
            }
            tmp[i * nj + j] = alpha * sum;
        }
    }

    // Second loop: D[i * nl + j] = beta * D[i * nl + j] + sum_k tmp[i * nj + k] * C[k * nl + j]
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nl; j++) {
            double acc = beta * D[i * nl + j];
            const double *tmp_row = tmp + i * nj;
            const double *c_col = C + j; // C[k*nl + j], column j
            for (long k = 0; k < nj; k++) {
                acc += tmp_row[k] * c_col[k * nl];
            }
            D[i * nl + j] = acc;
        }
    }
}
