/*
 * gemm: C = alpha * A * B + beta * C
 *
 * A is ni x nk, B is nk x nj, C is ni x nj, all row-major.
 * C is both input and output. The arrays do not overlap.
 *
 * The loops are ordered i-k-j so that the innermost loop walks
 * contiguous memory in both B and C, which is cache friendly and
 * lets the compiler vectorize it.
 */
void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* The caller guarantees the arrays do not overlap. */
    double *restrict Cr = C;
    const double *restrict Ar = A;
    const double *restrict Br = B;

    for (long i = 0; i < ni; i++) {
        double *crow = Cr + i * nj;

        /* Scale the current row of C by beta. */
        for (long j = 0; j < nj; j++)
            crow[j] *= beta;

        /* Accumulate alpha * A[i][k] * B[k][j] into C[i][j]. */
        for (long k = 0; k < nk; k++) {
            const double a = alpha * Ar[i * nk + k];
            const double *brow = Br + k * nj;

            for (long j = 0; j < nj; j++)
                crow[j] += a * brow[j];
        }
    }
}
