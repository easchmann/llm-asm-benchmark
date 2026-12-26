/*
 * atax.c -- y = A^T * (A * x)
 *
 * A is an m x n matrix stored row-major: element (i, j) is A[i*n + j].
 * x and y are n-element vectors, tmp is an m-element scratch vector that
 * receives the intermediate product A*x.  The sizes m and n are runtime
 * arguments; nothing is assumed about them.  By hypothesis none of the
 * arrays overlap, and m, n >= 1.
 *
 * Plain C11, no inline assembly, no intrinsics, no headers needed.
 */

#define ATAX_TILE   32   /* rows per tile in the second stage      */
#define ATAX_CHUNK  512  /* columns per chunk of y in the second stage */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* Local restrict copies: since the arrays are known not to overlap,
       this is valid and the compiler may then vectorize the loops, all
       without changing the required signature of the function.        */
    const double * restrict a  = A;
    const double * restrict xv = x;
    double       * restrict yv = y;
    double       * restrict tv = tmp;

    long i, j;

    /* ------------------------------------------------------------------
     * Stage 1: tv = A * x, one row of A at a time.
     * The dot product accumulates over j in increasing order.
     * ------------------------------------------------------------------ */
    for (i = 0; i < m; ++i) {
        const double *row = a + i * n;
        double s = 0.0;

        for (j = 0; j < n; ++j) {
            s += row[j] * xv[j];
        }
        tv[i] = s;
    }

    /* ------------------------------------------------------------------
     * Stage 2: yv = A^T * tv.
     *
     * Accumulated row by row so that A is always read sequentially,
     * with tiles of rows and chunks of columns so that the working set
     * (a tile slice of A plus the chunk of y being updated) stays small
     * and y is not evicted from cache on every row.
     *
     * For each fixed j the contributions are added in order of
     * increasing i, i.e. yj = ((0 + tv[0]*A(0,j)) + tv[1]*A(1,j)) + ...
     * ------------------------------------------------------------------ */
    for (long j0 = 0; j0 < n; j0 += ATAX_CHUNK) {
        long j1 = j0 + ATAX_CHUNK;
        if (j1 > n) {
            j1 = n;
        }

        for (j = j0; j < j1; ++j) {
            yv[j] = 0.0;
        }

        for (long i0 = 0; i0 < m; i0 += ATAX_TILE) {
            long i1 = i0 + ATAX_TILE;
            if (i1 > m) {
                i1 = m;
            }

            for (i = i0; i < i1; ++i) {
                const double *row = a + i * n + j0;
                const double t = tv[i];
                const long w = j1 - j0;

                for (j = 0; j < w; ++j) {
                    yv[j0 + j] += t * row[j];
                }
            }
        }
    }
}
