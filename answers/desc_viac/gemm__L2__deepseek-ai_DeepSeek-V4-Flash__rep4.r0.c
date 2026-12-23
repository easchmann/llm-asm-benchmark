#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    long i, j, k;
    
    // Handle alpha == 0 and beta == 1 case separately for potential optimization
    // But we keep it general to be safe.
    
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double sum = 0.0;
            const double *a_row = A + i * nk;
            const double *b_col = B + j;
            for (k = 0; k < nk; k++) {
                sum += a_row[k] * b_col[k * nj];
            }
            C[i * nj + j] = alpha * sum + beta * C[i * nj + j];
        }
    }
}
