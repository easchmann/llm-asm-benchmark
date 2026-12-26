/*  trmm():  triangular matrix-matrix update.
 *
 *  Memory layout:  A is m x m and B is m x n, both stored row-major, that is,
 *  element (i, j) of a matrix with c columns sits at index i*c + j.
 *
 *  A is unit lower triangular: the diagonal is understood to be 1 and only
 *  the strict lower entries A[k][i] with k > i are read; all other entries of
 *  A hold arbitrary values and are ignored.  B is input and output (A and B
 *  never overlap).
 *
 *      for i = 0 .. m-1, in increasing order:
 *          for j = 0 .. n-1:
 *              B[i][j] <- alpha * ( B[i][j]
 *                          + sum_{k = i+1 .. m-1} A[k][i] * B[k][j] )
 *
 *  Row i is built only from rows k > i, and rows are processed in increasing
 *  order, so a row that is used as a multiplier still holds its input values
 *  at the moment it is used.  The update is therefore valid in place.
 *
 *  Implementation:  plain C11, no headers, no inline assembly, no SIMD
 *  intrinsics.  The loop nest is tiled (jb: columns, ib: rows formed, kb:
 *  rows used as multipliers) so that the inner loop is one long contiguous
 *
 *      Bi[j] += a * Bk[j];
 *
 *  axpy that the compiler may vectorize, while rows of B are reused out of
 *  the cache.  The multipliers are always visited with k increasing, so the
 *  accumulation order, and hence the rounding, follows exactly the order of
 *  the sum in the formula above.  The scaling by alpha happens once per row,
 *  after its sum is complete.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const long JB = 128;   /* columns updated together        */
    const long IB = 64;    /* rows formed together            */
    const long KB = 64;    /* multiplier rows kept together   */

    long jb, ib, kb, i, j, k;
    long jend, iend, kend, ilast;

    for (jb = 0; jb < n; jb += JB) {
        jend = jb + JB;
        if (jend > n) jend = n;

        for (ib = 0; ib < m; ib += IB) {
            iend = ib + IB;
            if (iend > m) iend = m;

            /*  B[i] += sum_{k = i+1 .. m-1} A[k][i] * B[k]  for the rows i
             *  of this block.  The k loop runs upwards and only rows k > i
             *  are used, i.e. rows that have not been touched yet. */
            for (kb = ib + 1; kb < m; kb += KB) {
                kend = kb + KB;
                if (kend > m) kend = m;

                for (k = kb; k < kend; ++k) {
                    const double * restrict Bk = B + k * n;  /* row k of B */
                    const double *Ak = A + k * m;            /* row k of A */

                    ilast = (k < iend) ? k : iend;   /* need i < k */

                    for (i = ib; i < ilast; ++i) {
                        double a = Ak[i];                    /* A[k][i] */
                        double * restrict Bi = B + i * n;    /* row i of B */
                        for (j = jb; j < jend; ++j)
                            Bi[j] += a * Bk[j];
                    }
                }
            }

            /* scale the rows that have just been formed */
            if (alpha != 1.0) {
                for (i = ib; i < iend; ++i) {
                    double *Bi = B + i * n;
                    for (j = jb; j < jend; ++j)
                        Bi[j] *= alpha;
                }
            }
        }
    }
}
