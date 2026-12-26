#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; ++i) {
        // Update diagonal element C[i][i]
        double sum = 0.0;
        const double *A_i = A + i * m; // row i of A
        for (long k = 0; k < m; ++k) {
            sum += A_i[k] * A_i[k];
        }
        C[i * n + i] = alpha * sum + beta * C[i * n + i];

        // Update off-diagonal elements in lower triangle: j < i
        for (long j = 0; j < i; ++j) {
            const double *A_j = A + j * m; // row j of A
            double dot = 0.0;
            for (long k = 0; k < m; ++k) {
                dot += A_i[k] * A_j[k];  // A[i][k] * A[j][k] = A[i][k] * A[j][k]
            }
            // Since A*A^T is symmetric, only compute once for lower triangle
            // C[i][j] = alpha * dot + beta * C[i][j]  (but we only update lower triangle)
            C[i * n + j] = alpha * dot + beta * C[i * n + j];
        }
    }
}
