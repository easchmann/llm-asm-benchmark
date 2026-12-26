/*
 * gemm --  C := alpha * A * B + beta * C
 *
 * A is an ni x nk matrix, B is an nk x nj matrix and C is an ni x nj
 * matrix; all three are stored row major (element (i,j) of a matrix with
 * c columns lives at index i*c + j).  The arrays must not overlap.
 * ni, nj and nk are at least 1.
 *
 * This is a portable C implementation of the three loop nest.  It is
 * blocked for cache: a whole rectangular tile of C is updated in one go,
 * so the corresponding panels of A and B are only streamed from memory a
 * few times instead of once per row / column.  The innermost loop walks
 * along a row of C (contiguous memory) and simply accumulates
 *
 *      C[i][j] += (alpha * A[i][k]) * B[k][j]
 *
 * which is exactly the arithmetic the reference implementation performs,
 * in the same order, so the result matches it, while gcc can vectorise
 * this loop (no reduction, no aliasing thanks to `restrict`).
 */

/* Blocking factors.
 *   IB: rows of A (and of C) processed together
 *   JB: columns of B (and of C) processed together
 *   KB: inner dimension processed together
 * The chosen sizes keep a panel of A (IB*KB) and a panel of B (KB*JB) in
 * L2 and the piece of C that is being updated in L1.
 */
#define IB 128
#define JB 128
#define KB 256

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /*
     * C := beta * C.  This is done first, as a separate pass, so that the
     * additions below start from the same values as the naive
     * implementation (same rounding).
     */
    if (beta != 1.0) {
        double * restrict cp = C;
        const long n = ni * nj;
        for (long p = 0; p < n; ++p)
            cp[p] *= beta;
    }

    for (long ii = 0; ii < ni; ii += IB) {
        long iend = ii + IB;
        if (iend > ni)
            iend = ni;

        for (long jj = 0; jj < nj; jj += JB) {
            long jend = jj + JB;
            if (jend > nj)
                jend = nj;
            const long jcnt = jend - jj;

            for (long kk = 0; kk < nk; kk += KB) {
                long kend = kk + KB;
                if (kend > nk)
                    kend = nk;
                const long kcnt = kend - kk;

                for (long i = ii; i < iend; ++i) {
                    /* Row of C being updated and the matching row of A. */
                    double * restrict c = C + i * nj + jj;
                    const double * restrict arow = A + i * nk + kk;
                    /* First B row segment for this (kk, jj) tile. */
                    const double * restrict brows = B + kk * nj + jj;

                    for (long k = 0; k < kcnt; ++k) {
                        const double av = alpha * arow[k];
                        const double * restrict b = brows + k * nj;

                        /* Vectorisable walk along the row of C. */
                        for (long j = 0; j < jcnt; ++j)
                            c[j] += av * b[j];
                    }
                }
            }
        }
    }
}
