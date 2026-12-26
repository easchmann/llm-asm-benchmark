#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; ++i) {
        // Scale the diagonal element by beta, then add alpha * (A_i · A_i)
        double c_ii = beta * C[i * n + i];
        double sum = 0.0;
        for (long p = 0; p < m; ++p) {
            sum += A[i * m + p] * A[i * m + p];
        }
        C[i * n + i] = c_ii + alpha * sum;

        // For each lower off-diagonal element j < i
        for (long j = 0; j < i; ++j) {
            // Scale C[j][i] by beta (but note: we update C[i][j] in row-major, but C is symmetric, so we use C[i][j] as the lower entry)
            // Actually C is n×n, lower triangle means row i ≥ column j. So we update C[i*n + j] (row i, column j) with j < i.
            double c_ij = beta * C[i * n + j];
            sum = 0.0;
            for (long p = 0; p < m; ++p) {
                sum += A[i * m + p] * A[j * m + p];
            }
            C[i * n + j] = c_ij + alpha * sum;
        }
    }
}
