/*
 * heat3d - double-buffered 7-point heat diffusion on an n x n x n grid.
 *
 * Element (i, j, k) of either array lives at ((i * n) + j) * n + k
 * (the last index is the fastest varying one).  A and B never overlap and
 * both are read and written: every time step performs
 *
 *      B <- f(A)   then   A <- f(B)
 *
 * with
 *
 *      f(S)(i,j,k) = S(i,j,k)
 *          + 0.125 * (S(i+1,j,k) - 2 * S(i,j,k) + S(i-1,j,k))
 *          + 0.125 * (S(i,j+1,k) - 2 * S(i,j,k) + S(i,j-1,k))
 *          + 0.125 * (S(i,j,k+1) - 2 * S(i,j,k) + S(i,j,k-1))
 *
 * Only interior points 1..n-2 (in every dimension) are written, so the
 * faces of both arrays keep their initial values forever.
 *
 * The summands are evaluated in exactly the order shown above so the
 * result is well defined (bit for bit) when compiled under IEEE-754.
 *
 * Performance notes:
 *   - One pass at a fixed (i, j) touches five contiguous lines of the
 *     source (i-1, i+1, j-1, j+1 and the middle line at i, j) and writes
 *     one contiguous line of the destination.  All six streams are plain
 *     forward streams, so DRAM traffic is at its theoretical minimum
 *     (one read of the source and one write of the destination per point)
 *     and the hardware prefetcher covers them entirely - no tiling is
 *     required.
 *   - `restrict` tells gcc that the read and write streams never alias,
 *     and the k-loop has no carried dependencies, so it is loop vectorised
 *     by any decent -O2/-O3 build.
 */

static void sweep(long n, const double * restrict src, double * restrict dst)
{
    const long row   = n;
    const long plane = n * n;
    const long last  = n - 1;          /* interior range: 1 .. last-1 */

    for (long i = 1; i < last; ++i) {
        const double * restrict sim = src + (i - 1) * plane;
        const double * restrict si  = src + i * plane;
        const double * restrict sip = src + (i + 1) * plane;
        double * restrict di = dst + i * plane;

        for (long j = 1; j < last; ++j) {
            const double * restrict s_im = sim + j * row;        /* (i-1, j) */
            const double * restrict s_ip = sip + j * row;        /* (i+1, j) */
            const double * restrict s_jm = si + (j - 1) * row;   /* (i, j-1) */
            const double * restrict s_j0 = si + j * row;         /* (i, j)   */
            const double * restrict s_jp = si + (j + 1) * row;   /* (i, j+1) */
            double * restrict d = di + j * row;

            for (long k = 1; k < last; ++k) {
                const double c = s_j0[k];

                const double v =
                    ((c + 0.125 * (s_ip[k] - 2.0 * c + s_im[k]))
                            + 0.125 * (s_jp[k] - 2.0 * c + s_jm[k]))
                            + 0.125 * (s_j0[k + 1] - 2.0 * c + s_j0[k - 1]);

                d[k] = v;
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        sweep(n, A, B);        /* B <- f(A) */
        sweep(n, B, A);        /* A <- f(B) */
    }
}
