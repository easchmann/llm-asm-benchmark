/*
 * syrk -- symmetric rank-k update of the lower triangle of C.
 *
 *   C := beta * C + alpha * A * A^T      (only the entries j <= i)
 *
 * C is n x n and A is n x m, both stored row-major.
 *
 * The naive triple loop is inefficient in the innermost loop: it touches the
 * column A[*][k], whose elements are m doubles apart.  The implementation
 * below keeps a tile of C (SYRK_IBLOCK rows by SYRK_JBLOCK columns) as the
 * working set while k runs over the whole inner dimension, and stages the
 * needed data of A in a small contiguous buffer, so that the innermost loop is
 * a plain stride-one update ("axpy") of a piece of the tile row of C, which the
 * compiler vectorises nicely.
 *
 * Every C[i][j] is still updated one k at a time in increasing order of k, and
 * the multiplication is still (alpha * A[i][k]) * A[j][k], so the rounding of
 * each individual operation is the same as in the reference code.
 */

#define SYRK_JBLOCK 64
#define SYRK_IBLOCK 32

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    double staging[SYRK_JBLOCK];          /* 64 doubles = 512 bytes on the stack */
    long jb, ib, jend, iend, jlen, k, i, j, t;

    /* C <- beta * C, lower triangle only (the upper part is never touched). */
    for (i = 0; i < n; i++) {
        double *crow = C + i * n;
        for (j = 0; j <= i; j++)
            crow[j] *= beta;
    }

    /*
     * Tiles of C and A: the columns jb .. jend-1 of C and the rows jb .. jend-1
     * of A; the rows ib .. iend-1 of C and of A.  Because jb <= ib always
     * holds, only the rows i >= jb can have valid entries in this tile, and
     * for those rows the j-range is limited to j <= i (computed as "lim" below).
     */
    for (jb = 0; jb < n; jb += SYRK_JBLOCK) {
        jend = jb + SYRK_JBLOCK;
        if (jend > n) jend = n;
        jlen = jend - jb;

        for (ib = jb; ib < n; ib += SYRK_IBLOCK) {
            iend = ib + SYRK_IBLOCK;
            if (iend > n) iend = n;

            /* k runs in increasing order over the whole inner dimension. */
            for (k = 0; k < m; k++) {

                /* staging[t] == A[jb + t][k], contiguous for the inner loop. */
                for (t = 0; t < jlen; t++)
                    staging[t] = A[(jb + t) * m + k];

                for (i = ib; i < iend; i++) {
                    double *crow = C + i * n + jb;
                    const double ai = alpha * A[i * m + k];
                    long lim = i + 1 - jb;      /* number of valid entries j <= i */

                    if (lim > jlen) lim = jlen;
                    for (t = 0; t < lim; t++)
                        crow[t] += ai * staging[t];
                }
            }
        }
    }
}
