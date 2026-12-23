/*
 *  trmm :  B <- alpha * L * B
 *
 *  A is m x m, B is m x n, both row major.  L is the unit lower triangular
 *  matrix formed from the strictly lower triangular part of A:
 *
 *      L(i,i) = 1,  L(k,i) = A[k*m + i] for k > i.
 *
 *  A's diagonal and upper triangle are never used, and A is only read.
 *  B is used as input and output and is overwritten in place.
 *
 *  Straightforward semantics (for every i, j):
 *
 *      B[i,j] = alpha * ( B[i,j] + sum_{k=i+1}^{m-1} A[k,i] * B[k,j] )
 *
 *  Implementation
 *  --------------
 *  Row i only needs rows k > i of B, so rows may be replaced in increasing i
 *  order: at the moment a row is used as a source it has not been touched
 *  yet (row r is only written during the update steps that use source rows
 *  k > r).  Hence the algorithm works directly on B without a temporary.
 *
 *  Blocked structure: the columns of B are processed in panels of NB panel
 *  columns, the rows of B are processed in blocks of BI rows.  Inside a
 *  block, one source row at a time is combined with the rows of the block,
 *  and the innermost loop walks the columns of the panel with unit stride
 *  (this is the rank-1 update
 *
 *      B[i,panel] += A[k,i] * B[k,panel]
 *
 *  for i in the block).  The tile of B that is written stays in the L1 cache
 *  across the whole source loop, while the source rows are streamed in once
 *  per row block instead of once per row.  The innermost loop is contiguous,
 *  alias free (restrict) and therefore vectorized by the compiler.
 *
 *  The summands for a given row are added in increasing k exactly as in the
 *  scalar formulation above, so the results are numerically identical.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /* block sizes (tuned for the cache hierarchy of a typical x86-64 CPU) */
    const long BI = 48;   /* rows of B updated together (tile: 48*32*8 = 12kB) */
    const long NB = 32;   /* columns of B processed together                  */

    const double * restrict Ap = A;
    double * restrict Bp0 = B;

    long i, j, k;

    if (m <= 0 || n <= 0) {
        return;
    }

    const int scale = (alpha != 1.0);

    for (long jb = 0; jb < n; jb += NB) {
        long nb = n - jb;
        if (nb > NB) {
            nb = NB;
        }
        double *Bp = Bp0 + jb;

        for (long i0 = 0; i0 < m; i0 += BI) {
            long iend = i0 + BI;
            if (iend > m) {
                iend = m;
            }
            double *Brow = Bp + i0 * n;       /* first row of this block */

            /*
             * Update rows i0 .. iend-1.  For a source row k only the rows
             * i < min(k, iend) need it, i.e. the rows of the block that lie
             * above row k.  The source row itself is never written before it
             * is read, because rows are written only during iterations k' > k.
             */
            for (k = i0 + 1; k < m; ++k) {
                const double * restrict bsrc = Bp + k * n;
                const double *Arow = Ap + k * m + i0;   /* A[k, i0 ...] */
                long nrow = (k < iend) ? (k - i0) : (iend - i0);

                for (i = 0; i < nrow; ++i) {
                    double a = Arow[i];
                    if (a != 0.0) {
                        double * restrict bdst = Brow + i * n;
                        for (j = 0; j < nb; ++j) {
                            bdst[j] += a * bsrc[j];
                        }
                    }
                }
            }

            /* finally scale the freshly computed rows */
            if (scale) {
                for (i = i0; i < iend; ++i) {
                    double * restrict bdst = Bp + i * n;
                    for (j = 0; j < nb; ++j) {
                        bdst[j] *= alpha;
                    }
                }
            }
        }
    }
}
