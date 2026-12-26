/*  gemm:    C <- alpha * A * B + beta * C
 *
 *  Row-major storage:  A is ni x nk, B is nk x nj, C is ni x nj;
 *  the element (i, j) of a matrix with c columns lives at index i*c + j.
 *  C is read and written, A and B are read-only, the three arrays never
 *  overlap.  ni, nj, nk >= 1.
 *
 *  Plain C11, cache-blocked (MC x KC x NC) and register-blocked (MR x NR),
 *  no intrinsics, no inline assembly, no library calls.
 */

#define MC 64      /* rows of one macro-kernel block of A  */
#define KC 128     /* blocking factor along k              */
#define NC 256     /* cols of one macro-kernel block of B  */
#define MR 4       /* rows of the register tile            */
#define NR 4       /* cols of the register tile            */


/*  C += alpha * (A * B) for one MR x NR tile of C.
 *  A, B and C point at the upper-left corners of the corresponding
 *  sub-matrices, lda/ldb/ldc are the row strides, K is the length of
 *  the contraction (k) dimension.  The products are accumulated over k
 *  in natural order, alpha is applied to the finished sum.
 */
static void micro_full(long K,
                       const double * restrict A, long lda,
                       const double * restrict B, long ldb,
                       double * restrict C, long ldc,
                       double alpha)
{
    double acc[MR][NR];
    long i, j, k;

    for (i = 0; i < MR; ++i)
        for (j = 0; j < NR; ++j)
            acc[i][j] = 0.0;

    for (k = 0; k < K; ++k) {
        const double * restrict brow = B + k * ldb;
        for (i = 0; i < MR; ++i) {
            double a = A[i * lda + k];
            for (j = 0; j < NR; ++j)
                acc[i][j] += a * brow[j];
        }
    }

    if (alpha != 1.0) {
        for (i = 0; i < MR; ++i)
            for (j = 0; j < NR; ++j)
                acc[i][j] *= alpha;
    }

    for (i = 0; i < MR; ++i)
        for (j = 0; j < NR; ++j)
            C[i * ldc + j] += acc[i][j];
}


/*  Same as micro_full, but for a partial tile: 1 <= rows <= MR,
 *  1 <= cols <= NR.  Used for the fringes of the blocked algorithm.
 */
static void micro_edge(long rows, long cols, long K,
                       const double * restrict A, long lda,
                       const double * restrict B, long ldb,
                       double * restrict C, long ldc,
                       double alpha)
{
    double acc[MR][NR];
    long i, j, k;

    for (i = 0; i < rows; ++i)
        for (j = 0; j < cols; ++j)
            acc[i][j] = 0.0;

    for (k = 0; k < K; ++k) {
        const double * restrict brow = B + k * ldb;
        for (i = 0; i < rows; ++i) {
            double a = A[i * lda + k];
            for (j = 0; j < cols; ++j)
                acc[i][j] += a * brow[j];
        }
    }

    if (alpha != 1.0) {
        for (i = 0; i < rows; ++i)
            for (j = 0; j < cols; ++j)
                acc[i][j] *= alpha;
    }

    for (i = 0; i < rows; ++i)
        for (j = 0; j < cols; ++j)
            C[i * ldc + j] += acc[i][j];
}


/*  C(rows x cols) += alpha * A(rows x K) * B(K x cols) for one
 *  MC x NC panel pair.  Inner loop order keeps MR rows of A hot in
 *  L1 while streaming the rows of B and the rows of C.
 */
static void macro_kernel(long rows, long cols, long K,
                         const double * restrict A, long lda,
                         const double * restrict B, long ldb,
                         double * restrict C, long ldc,
                         double alpha)
{
    long i, j;

    for (i = 0; i + MR <= rows; i += MR) {
        const double * restrict ar = A + i * lda;
        double * restrict cr = C + i * ldc;

        for (j = 0; j + NR <= cols; j += NR)
            micro_full(K, ar, lda, B + j, ldb, cr + j, ldc, alpha);
        if (j < cols)
            micro_edge(MR, cols - j, K, ar, lda, B + j, ldb,
                       cr + j, ldc, alpha);
    }

    if (i < rows) {
        const double * restrict ar = A + i * lda;
        double * restrict cr = C + i * ldc;
        long rows_left = rows - i;

        for (j = 0; j + NR <= cols; j += NR)
            micro_edge(rows_left, NR, K, ar, lda, B + j, ldb,
                       cr + j, ldc, alpha);
        if (j < cols)
            micro_edge(rows_left, cols - j, K, ar, lda, B + j, ldb,
                       cr + j, ldc, alpha);
    }
}


void gemm(long ni, long nj, long nk, double alpha, double beta,
          double * C, const double * A, const double * B)
{
    long i, j, k;

    /* ---- alpha == 0 : only the update of C matters ---- */
    if (alpha == 0.0) {
        long nij;
        if (beta == 0.0) {
            for (nij = 0; nij < ni * nj; ++nij)
                C[nij] = 0.0;
        } else if (beta != 1.0) {
            for (nij = 0; nij < ni * nj; ++nij)
                C[nij] *= beta;
        }
        return;
    }

    /* ---- scale the old content of C by beta once ---- */
    {
        long nij;
        if (beta == 0.0) {
            for (nij = 0; nij < ni * nj; ++nij)
                C[nij] = 0.0;
        } else if (beta != 1.0) {
            for (nij = 0; nij < ni * nj; ++nij)
                C[nij] *= beta;
        }
    }

    /* ---- C += alpha * (A * B), cache blocked ---- */
    for (k = 0; k < nk; k += KC) {
        long kb = nk - k;
        if (kb > KC)
            kb = KC;

        for (i = 0; i < ni; i += MC) {
            long ib = ni - i;
            if (ib > MC)
                ib = MC;

            for (j = 0; j < nj; j += NC) {
                long jb = nj - j;
                if (jb > NC)
                    jb = NC;

                macro_kernel(ib, jb, kb,
                             A + i * nk + k, nk,
                             B + k * nj + j, nj,
                             C + i * nj + j, nj,
                             alpha);
            }
        }
    }
}
