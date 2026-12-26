/*
 * y = alpha * (A * x) + beta * (B * x)
 *
 *   A, B : n x n, row major  (element (i,j) at i*n + j)
 *   tmp  : length n scratch (holds A*x at the end), contents irrelevant
 *   x    : length n input
 *   y    : length n output, overwritten completely
 *
 * All five arrays are known not to overlap, so restrict is used to let the
 * compiler drop all dependency checks.
 *
 * The kernel reads, for every element pair A[i,j], B[i,j], a single x[j] and
 * issues two accumulations, which balances the load ports against the fp
 * units.
 *
 * Tiles: RB consecutive rows share one contiguous slice of x of length CB.
 * That reduces the traffic on x from n*n to roughly n*n/RB, while A and B are
 * still streamed exactly once, in chunks of CB elements per row.
 *
 * For a fixed row i the index j increases strictly monotonically (column
 * tiles are visited in increasing order, and inside a tile k increases), so
 * the round-up of each accumulation is exactly the same as in the naive loop.
 */

void gesummv(long n, double alpha, double beta,
             const double *restrict A,
             const double *restrict B,
             double *restrict tmp,
             const double *restrict x,
             double *restrict y)
{
    const long RB = 8;    /* rows sharing one x slice                */
    const long CB = 512;  /* column tile (double elements per row)   */

    for (long i0 = 0; i0 < n; i0 += RB) {
        long i1 = i0 + RB;
        if (i1 > n) {
            i1 = n;
        }

        /* fresh accumulators for the rows of this tile */
        for (long i = i0; i < i1; ++i) {
            tmp[i] = 0.0;
            y[i]   = 0.0;
        }

        for (long j0 = 0; j0 < n; j0 += CB) {
            long j1 = j0 + CB;
            if (j1 > n) {
                j1 = n;
            }

            const long m     = j1 - j0;       /* valid for every row here */
            const double *xp = x + j0;

            const double *ap = A + i0 * n + j0;
            const double *bp = B + i0 * n + j0;
            double       *tp = tmp + i0;
            double       *yp = y + i0;

            for (long i = i0; i < i1; ++i) {
                const double *a = ap;
                const double *b = bp;
                double sA = tp[0];
                double sB = yp[0];

                long k = 0;

                /* unrolled by two: fewer loop tests, longer dependency chains */
                for (k = 0; k + 1 < m; k += 2) {
                    const double x0 = xp[k];
                    const double x1 = xp[k + 1];

                    sA = a[k]     * x0 + sA;
                    sB = b[k]     * x0 + sB;

                    sA = a[k + 1] * x1 + sA;
                    sB = b[k + 1] * x1 + sB;
                }

                for (; k < m; ++k) {
                    const double xv = xp[k];

                    sA = a[k] * xv + sA;
                    sB = b[k] * xv + sB;
                }

                tp[0] = sA;       /* partial A*x */
                yp[0] = sB;       /* partial B*x */

                ap += n;
                bp += n;
                ++tp;
                ++yp;
            }
        }

        /* y = alpha * (A x) + beta * (B x) */
        for (long i = i0; i < i1; ++i) {
            y[i] = alpha * tmp[i] + beta * y[i];
        }
    }
}
