/*
 * gemm: C = alpha * A * B + beta * C
 *
 * A is ni x nk, B is nk x nj, C is ni x nj, all stored row-major:
 * element (i, j) of a matrix with c columns is at index i*c + j.
 * C is read and written.  The caller guarantees no two arrays overlap.
 */
void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    double *restrict c = C;
    const double *restrict a = A;
    const double *restrict b = B;

    for (long i = 0; i < ni; ++i) {
        double *restrict crow = c + i * nj;
        const double *arow = a + i * nk;

        /* Scale row i of C by beta. */
        for (long j = 0; j < nj; ++j)
            crow[j] = beta * crow[j];

        /* Accumulate alpha * A(i,k) * B(k,:) for each k. */
        for (long k = 0; k < nk; ++k) {
            const double aik = alpha * arow[k];
            const double *restrict brow = b + k * nj;

            for (long j = 0; j < nj; ++j)
                crow[j] += aik * brow[j];
        }
    }
}
