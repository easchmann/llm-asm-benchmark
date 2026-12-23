/* gemm.c
 *
 * Computes C = alpha * A * B + beta * C.
 *
 * A is ni x nk, B is nk x nj, C is ni x nj, all row-major.
 * C is updated in place starting from its initial values.
 */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; ++i) {
        double *c_row = C + i * nj;
        const double *a_row = A + i * nk;

        /* Scale row i of C by beta. */
        for (long j = 0; j < nj; ++j) {
            c_row[j] *= beta;
        }

        /* Accumulate alpha * A[i][k] * B[k][:] into row i of C.
         * The i-k-j loop order walks B and C rows sequentially,
         * which is cache- and prefetch-friendly for row-major data. */
        for (long k = 0; k < nk; ++k) {
            const double a = alpha * a_row[k];
            const double *b_row = B + k * nj;
            for (long j = 0; j < nj; ++j) {
                c_row[j] += a * b_row[j];
            }
        }
    }
}
