/*
 * trmm :  B <- alpha * A^T * B
 *
 * A is m x m, unit lower triangular, row-major (row stride m).
 * Only A(k,i) with k > i is referenced; everything else is ignored.
 *
 * The specified computation is, for i = 0 .. m-1 in increasing order,
 *     B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] ),
 * where the rows k > i read on the right hand side are the *original*
 * values of B, because those rows are updated later (rows are handled
 * in increasing order).
 *
 * Implementation notes
 * --------------------
 *  - The update is written as "B[i] += A[k][i] * B[k] for k = i+1..m-1,
 *    then multiply row i by alpha".  Looping over the source row k in
 *    increasing order keeps every source row untouched at the moment it
 *    is read (only rows *above* the source are written), so the whole
 *    operation can be done in place with no temporary storage.
 *    For every element the additions are performed in exactly the order
 *    i+1, i+2, ..., m-1 and alpha is applied last, matching the
 *    definition literally.
 *  - The columns of B are processed in panels.  Within a panel the
 *    m x nb block of B that the loop nest touches stays in cache, which
 *    keeps the off-chip traffic at O(m*n) instead of O(m*m*n).
 *  - Each pseudo "matvec" step is one contiguous inner loop over j
 *    (operating on row panels), and each row of A is read contiguously.
 *  - No temporaries, no dynamic allocation, no headers needed.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const double * restrict Ar;
    double * restrict Br;
    unsigned long M, N, nb, j0, j1, j, i, k;

    if (m <= 0 || n <= 0) {
        return;
    }

    Ar = A;
    Br = B;
    M = (unsigned long)m;
    N = (unsigned long)n;

    /* Panel width: keep ~256 KiB of B (m panels x nb columns x 8 bytes)
       active in cache. */
    nb = 32768UL / M;
    if (nb < 16UL)  nb = 16UL;
    if (nb > 128UL) nb = 128UL;
    if (nb > N)     nb = N;

    for (j0 = 0; j0 < N; j0 += nb) {
        j1 = j0 + nb;
        if (j1 > N) {
            j1 = N;
        }

        /*  B <- B + A_strict_lower^T * B   (in place)                */
        /*  k is the source row; rows i < k are the ones updated,     */
        /*  so row k still holds its original values.                  */
        for (k = 1; k < M; ++k) {
            const double *ak = Ar + k * M;   /* row k of A            */
            const double *bk = Br + k * N;   /* row k of B (original) */

            for (i = 0; i < k; ++i) {
                const double a = ak[i];      /* A(k,i),  k > i        */
                double *bi = Br + i * N;

                for (j = j0; j < j1; ++j) {
                    bi[j] += a * bk[j];
                }
            }
        }

        /* Scale the fully accumulated rows of this panel by alpha.   */
        if (alpha != 1.0) {
            for (i = 0; i < M; ++i) {
                double *bi = Br + i * N;

                for (j = j0; j < j1; ++j) {
                    bi[j] *= alpha;
                }
            }
        }
    }
}
