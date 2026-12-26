#include <math.h>

/*
 * Computes B = alpha * A^T * B, where A is an m x m unit lower triangular
 * matrix (diagonal implicitly 1, only strictly lower entries meaningful)
 * and B is an m x n matrix. Both matrices are row-major. B is overwritten.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long i, j, k;

    /*
     * (A^T)(i, k) = A(k, i), which is nonzero only when k >= i
     * (strictly lower part of A, plus implicit unit diagonal).
     *
     * Therefore:
     *   B_new(i, j) = alpha * sum_{k=i}^{m-1} A(k, i) * B(k, j)
     *               = alpha * ( B(i, j) + sum_{k=i+1}^{m-1} A(k, i) * B(k, j) )
     *
     * We must read the full original row i of B before computing, but since
     * row i of B is only needed for computing row i itself (rows k > i read
     * their own rows, and row i was already consumed by no earlier row),
     * updating B in place row by row is safe.
     */
    for (i = 0; i < m; i++) {
        double *restrict Bi = B + i * n;
        const double *restrict Ai = A + i * m; /* A(i, :) ; we need A(k, i) */

        for (j = 0; j < n; j++) {
            double acc = Bi[j]; /* contribution of the unit diagonal */

            for (k = i + 1; k < m; k++) {
                acc += A[k * m + i] * B[k * n + j];
            }

            Bi[j] = alpha * acc;
        }
    }
}
