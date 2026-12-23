/* C11 implementation of a general dense matrix multiply, row-major layout:
 *
 *     C <- alpha * A * B + beta * C
 *
 * A : ni x nk, B : nk x nj, C : ni x nj, all row-major (element (i,j) of a
 * matrix with c columns lives at index i*c + j).  The three arrays do not
 * overlap.
 *
 * The accumulation is performed in the same order as in the specification:
 * C is scaled by beta first, then the contributions alpha*A[i][k]*B[k][j]
 * are added for k = 0, 1, ..., nk-1.  (For a fixed (i,j) this is exactly the
 * sequence of updates of the reference, hence it is also bit-for-bit equal to
 * it.)
 *
 * Implementation note: a block of BI rows of C and BJ columns of C is kept in
 * the pipeline; the running k loop streams one row of B at a time and each
 * inner loop is a contiguous "scaled axpy", which gcc can auto-vectorize
 * without alias checks thanks to the restrict pointers.  The tile
 * BI x BJ together with the streamed row of B fits comfortably into L1.
 */

void gemm(long ni, long nj, long nk,
          double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* BI * BJ * sizeof(double) = 16 KB of active C slice => fits in L1. */
    enum { BI = 8, BJ = 256 };

    /* Local copies: the caller guarantees that the three arrays do not overlap,
       which is expressed with restrict so the inner loops need no alias tests. */
    double       * restrict Cp = C;
    const double * restrict Ap = A;
    const double * restrict Bp = B;

    long e, t, i0, j0, i, j, k;

    /* C <- beta * C ; every element undergoes exactly the multiply written in
       the specification (including the corner cases with zeroes/infinities). */
    e = ni * nj;
    for (t = 0; t < e; ++t)
        Cp[t] = beta * Cp[t];

    for (i0 = 0; i0 < ni; i0 += BI) {
        const long i1 = (i0 + BI <= ni) ? i0 + BI : ni;

        for (j0 = 0; j0 < nj; j0 += BJ) {
            const long j1 = (j0 + BJ <= nj) ? j0 + BJ : nj;
            const long bj = j1 - j0;

            for (k = 0; k < nk; ++k) {
                const double *brow = Bp + k * nj + j0;

                for (i = i0; i < i1; ++i) {
                    double *crow = Cp + i * nj + j0;
                    const double a = alpha * Ap[i * nk + k];

                    for (j = 0; j < bj; ++j)
                        crow[j] += a * brow[j];
                }
            }
        }
    }
}
