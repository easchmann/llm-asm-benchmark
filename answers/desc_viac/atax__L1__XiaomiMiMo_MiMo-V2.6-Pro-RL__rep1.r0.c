/*
 * atax.c -- ATAX kernel:  y = A^T (A x)
 *
 * A   : m x n matrix, row-major, element (i, j) at A[i*n + j]
 * x   : n elements (input)
 * y   : n elements (output only, initialised by this function)
 * tmp : m elements (scratch)
 *
 * The loops are written in exactly the order prescribed by the
 * specification:
 *
 *   1. y[j] <- 0                                    for all j
 *   2. for i = 0 .. m-1:
 *        tmp[i] <- sum_j A[i][j] * x[j]             (accumulate in increasing j)
 *        y[j]   <- y[j] + A[i][j] * tmp[i]          for all j, accumulate in increasing i
 *
 * Each y[j] is therefore a single addition chain whose terms are added in
 * increasing i, and each tmp[i] is a single addition chain in increasing j,
 * exactly as specified (so the floating-point results are bit-identical to
 * the reference loop nest).
 *
 * The arrays do not overlap, hence 'restrict' is a valid promise to the
 * compiler; it lets it hoist loads/stores of x[], y[] and tmp[] out of the
 * inner loops.  No libraries are needed.
 */

void atax(long m,
          long n,
          const double * restrict A,
          const double * restrict x,
          double * restrict y,
          double * restrict tmp)
{
    long i;
    long j;

    /* 1) y <- 0 */
    for (j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    /* 2) one row at a time: the row of A is touched twice in a row, so it
     *    stays in cache between the dot product and the rank-one update. */
    for (i = 0; i < m; ++i) {
        const double * restrict Ai = A + i * n;   /* row i */
        double t;

        /* tmp[i] = dot(Ai, x) */
        t = 0.0;
        for (j = 0; j < n; ++j) {
            t += Ai[j] * x[j];
        }
        tmp[i] = t;

        /* y += Ai * tmp[i] */
        for (j = 0; j < n; ++j) {
            y[j] += Ai[j] * t;
        }
    }
}
