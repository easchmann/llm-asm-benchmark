#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; i++) {
        // Scale the lower triangle of row i by beta
        for (long j = 0; j <= i; j++) {
            C[i * n + j] *= beta;
        }
        // Accumulate alpha * A[i,:] * A[j,:]^T for all j <= i
        for (long k = 0; k < m; k++) {
            double a_ik = A[i * m + k];
            if (a_ik != 0.0) {  // optional optimization for sparse
                double alpha_a_ik = alpha * a_ik;
                for (long j = 0; j <= i; j++) {
                    C[i * n + j] += alpha_a_ik * A[j * m + k];
                }
            }
        }
    }
}
