/*  trmm():  triangular matrix-matrix update.
 *
 *  Memory layout:  A is m x m and B is m x n, both stored row-major, i.e.
 *  element (i, j) of a matrix with c columns sits at index i*c + j.
 *
 *  A is unit lower triangular: its diagonal is understood to be 1 and only
 *  the strict lower entries A[k][i] with k > i are used; every other entry of
 *  A is ignored.  B is both input and output (A and B never overlap).
 *
 *  The result is
 *
 *      for i = 0 .. m-1, in increasing order:
 *          for j = 0 .. n-1:
 *              B[i][j] <- alpha * ( B[i][j] +
 *                          sum_{k = i+1 .. m-1} A[k][i] * B[k][j] )
 *
 *  While row i is formed only rows k > i are read, and rows are visited in
 *  increasing order, so every row used as a multiplier still holds its input
 *  values at the moment it is used.  This makes the update possible in place.
 *
 *  Implementation: plain C11, no headers, no intrinsics, no inline assembly.
 *  The loop nest is tiled (jb: columns, ib: rows being formed, kb: rows used
 *  as multipliers) so that the inner loop is one long contiguous
 *
 *      Bi[j] += a * Bk[j];        /* AXPY */
 *
 *  which a C compiler can vectorize.  The terms of the sum for a row are
 *  still added with k increasing, so the evaluation order described above is
 *  preserved.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const long JB = 128;   /* number of columns updated together    */
    const long IB = 64;    /* number of rows formed together        */
    const long KB = 64;    /* number of multiplier rows kept together */

    long jb, ib, kb, i, k, j;
    long jend, iend, kend, ilast;

    for (jb = 0; jb < n; jb += JB) {
        jend = (jb + JB < n) ? jb + JB : n;

        for (ib = 0; ib < m; ib += IB) {
            iend = (ib + IB < m) ? ib + IB : m;

            /*  B[i] += sum_{k=i+1..m-1} A[k][i] * B[k]  for the rows i of
             *  this block.  The kb and k loops run over k in increasing
             *  order and only rows k > i are used as multipliers, i.e. rows
             *  that have not been touched yet. */
            for (kb = ib + 1; kb < m; kb += KB) {
                kend = (kb + KB < m) ? kb + KB : m;

                for (k = kb; k < kend; ++k) {
                    const double * restrict Bk = B + k * n;   /* row k of B */
                    const double *Ak = A + k * m;             /* row k of A */
                    ilast = (k < iend) ? k : iend;            /* need i < k */

                    for (i = ib; i < ilast; ++i) {
                        double a = Ak[i];            /* A[k][i], with k > i */
                        double * restrict Bi = B + i * n;
                        for (j = jb; j < jend; ++j)
                            Bi[j] += a * Bk[j];
                    }
                }
            }

            /* finally scale the rows that have just been set up */
            for (i = ib; i < iend; ++i) {
                double *Bi = B + i * n;
                for (j = jb; j < jend; ++j)
                    Bi[j] *= alpha;
            }
        }
    }
}
