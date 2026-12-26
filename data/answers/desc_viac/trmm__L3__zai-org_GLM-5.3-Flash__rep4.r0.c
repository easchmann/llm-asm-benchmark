/*
 * trmm:  B := alpha * A^T * B
 *
 * A is m x m unit lower triangular, stored row-major, but ONLY the strictly
 * lower part (elements A(k,i) with k > i) is guaranteed valid; the diagonal
 * is implicitly 1 and the upper part must be ignored.  B is m x n,
 * row-major, overwritten in place.
 *
 * Mathematically, row i of the result is
 *
 *     y_i(j) = alpha * ( B_i(j) + sum_{k>i} A(k,i) * B_k(j) )
 *
 * where the B rows on the right-hand side are the ORIGINAL values.
 * Therefore we cannot do a naive in-place sweeping update: a source row
 * must never be read after it has been overwritten.  Processing target
 * rows i in increasing order is safe (rows k > i are still untouched when
 * row i is computed), but requires an accumulator for a chunk of a row,
 * so the columns of B are processed in blocks that fit a small stack
 * buffer.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /* Column block size: 512 doubles = 4 KiB of stack accumulator. */
    enum { JB = 512 };

    if (m < 1 || n < 1)
        return;

    double acc[JB];

    for (long j0 = 0; j0 < n; j0 += JB) {
        const long jn = (n - j0 < JB) ? (n - j0) : JB;

        for (long i = 0; i < m; ++i) {
            double       *Bi = B + i * n + j0;

            /* Start with the unit-diagonal contribution: 1 * B_i(j). */
            for (long j = 0; j < jn; ++j)
                acc[j] = Bi[j];

            /* Add the strictly-lower-triangular contributions.
             * A(k,i) is read with stride m down column i — only elements
             * with k > i, i.e. the valid part of A, are ever touched. */
            const double *Aki = A + (i + 1) * m + i;   /* A(i+1, i) */
            for (long k = i + 1; k < m; ++k, Aki += m) {
                const double aik = *Aki;
                const double *Bk = B + k * n + j0;
                for (long j = 0; j < jn; ++j)
                    acc[j] += aik * Bk[j];
            }

            /* Scale and write back.  All source rows read here
             * (k >= i) still hold their original values, because only
             * rows 0 .. i-1 have been overwritten so far. */
            for (long j = 0; j < jn; ++j)
                Bi[j] = alpha * acc[j];
        }
    }
}
