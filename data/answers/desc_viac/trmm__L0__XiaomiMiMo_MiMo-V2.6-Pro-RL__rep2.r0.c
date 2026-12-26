/*
 * trmm():  B := alpha * tril(A) * B
 *
 * A is an m x m unit lower triangular matrix (row major, lda = m); its
 * diagonal is implicitly 1 and everything at or above the diagonal is
 * ignored.  Only the entries A[k][i] with k > i are used.
 *
 * Semantics (identical to the reference loop nest):
 *
 *     for i = 0..m-1
 *         for j = 0..n-1
 *             B[i][j] += sum_{k=i+1..m-1} A[k][i] * B[k][j]
 *             B[i][j]  = alpha * B[i][j]
 *
 * The summands of an individual element are always added in strictly
 * increasing k order and alpha is applied afterwards, so the floating
 * point result is obtained with the same rounding order as the reference.
 *
 * Strategy
 * --------
 * Columns of B are independent, so n is split into slabs ("column blocks")
 * that are processed one after the other; inside a slab, rows are handled in
 * blocks of RB rows.  For a row block [p, p+ib) the residue updated is
 *
 *      B[p : p+ib, jb] =  (triangular part within the block)
 *                       + (contributions from rows below the block)
 *
 * and only after that the finished rows are scaled by alpha.  Rows below the
 * block are still untouched input at that moment, and rows of the block that
 * are already written are never read again, which is exactly the order in
 * which the reference loop nest updates B.
 *
 * The RB x CB residue of B that is being updated (16 KiB here) stays in L1,
 * the streams of A and B below the block pass through cache once per column
 * block and row block, which keeps the off-chip traffic close to O(m*n).
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const double * restrict Ap = A;   /* A and B are declared not to overlap */
    double * restrict Bp = B;

    const long lda = m;               /* row stride of A */
    const long ldb = n;               /* row stride of B */

    const long RB = 64;               /* rows of B per macro block   */
    const long CB = 32;               /* columns of B per column slab */

    long j0, p, i, k, j;

    if (m <= 0 || n <= 0)
        return;

    for (j0 = 0; j0 < n; j0 += CB) {
        long jb = n - j0;
        if (jb > CB)
            jb = CB;                  /* 1 <= jb <= CB */

        for (p = 0; p < m; p += RB) {
            long mb = m - p;          /* rows remaining at row p */
            long ib = mb;
            if (ib > RB)
                ib = RB;              /* 1 <= ib <= RB */

            /* a0 points at A(p,p), b0 at B(p,j0); the stride of the
               sub-matrix of A is still lda, because both row and column
               index have been advanced by p. */
            const double *a0 = Ap + p * lda + p;
            double *b0 = Bp + p * ldb + j0;

            /* (a) part of the sum coming from rows inside the block.
               For a fixed (i,j) the running index k increases. */
            for (i = 0; i < ib; i++) {
                double *bi = b0 + i * ldb;
                for (k = i + 1; k < ib; k++) {
                    const double aki = a0[k * lda + i];
                    const double *bk = b0 + k * ldb;
                    for (j = 0; j < jb; j++)
                        bi[j] += aki * bk[j];
                }
            }

            /* (b) part of the sum coming from rows below the block;
               these rows are still the input values.  k runs upwards, so
               the contributions of (i,j) are again added in increasing k. */
            for (k = ib; k < mb; k++) {
                const double *bk = b0 + k * ldb;
                const double *ak = a0 + k * lda;   /* row k of A, only A(k,*) needed */
                for (i = 0; i < ib; i++) {
                    double *bi = b0 + i * ldb;
                    const double aki = ak[i];      /* A(k,i), i < k  */
                    for (j = 0; j < jb; j++)
                        bi[j] += aki * bk[j];
                }
            }

            /* (c) the rows written above are now finished: apply alpha. */
            for (i = 0; i < ib; i++) {
                double *bi = b0 + i * ldb;
                for (j = 0; j < jb; j++)
                    bi[j] *= alpha;
            }
        }
    }
}
