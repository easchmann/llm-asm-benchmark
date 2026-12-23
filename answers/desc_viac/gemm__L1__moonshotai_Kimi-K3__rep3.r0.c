/* gemm -- C <- beta * C + alpha * A * B
 *
 * A is ni x nk, B is nk x nj, C is ni x nj, all row-major:
 * element (i, j) of a matrix with c columns is at index i*c + j.
 *
 * C is in/out: it is first scaled by beta, then alpha * A * B is
 * accumulated into it.  The loop order follows the specification
 * exactly.  The arrays are guaranteed not to overlap, so local
 * restrict-qualified pointers are used to expose that fact.
 */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    double *restrict Cp = C;
    const double *restrict Ap = A;
    const double *restrict Bp = B;

    for (long i = 0; i < ni; ++i) {
        double *restrict crow = Cp + i * nj;
        const double *restrict arow = Ap + i * nk;

        /* C[i][j] <- beta * C[i][j] */
        for (long j = 0; j < nj; ++j)
            crow[j] = beta * crow[j];

        /* C[i][j] <- C[i][j] + alpha * A[i][k] * B[k][j] */
        for (long k = 0; k < nk; ++k) {
            const double aa = alpha * arow[k];
            const double *restrict brow = Bp + k * nj;

            for (long j = 0; j < nj; ++j)
                crow[j] = crow[j] + aa * brow[j];
        }
    }
}
