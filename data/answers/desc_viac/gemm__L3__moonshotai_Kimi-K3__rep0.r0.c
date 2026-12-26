/*
 * gemm.c
 *
 * Computes C = alpha * A * B + beta * C.
 *
 * A is ni x nk, B is nk x nj and C is ni x nj, all stored row-major.
 * C is both input and output.  The caller guarantees that A, B and C
 * do not overlap and that ni, nj, nk >= 1.
 *
 * Plain C11; no external headers are needed.
 */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* Local restrict-qualified copies of the pointers let the compiler
       exploit the guaranteed absence of aliasing between A, B and C. */
    double *restrict c = C;
    const double *restrict a = A;
    const double *restrict b = B;

    for (long i = 0; i < ni; ++i) {
        double *restrict ci = c + i * nj;   /* row i of C */

        /* First scale the i-th row of C by beta. */
        for (long j = 0; j < nj; ++j)
            ci[j] = beta * ci[j];

        /* Then accumulate alpha * A[i][k] * B[k][j] into C[i][j].
           The i-k-j loop order traverses rows of B and C sequentially,
           which is cache friendly, while each C[i][j] is still updated
           in increasing k order (matching the canonical formulation). */
        for (long k = 0; k < nk; ++k) {
            const double aik = alpha * a[i * nk + k];
            const double *restrict bk = b + k * nj;   /* row k of B */
            for (long j = 0; j < nj; ++j)
                ci[j] += aik * bk[j];
        }
    }
}
