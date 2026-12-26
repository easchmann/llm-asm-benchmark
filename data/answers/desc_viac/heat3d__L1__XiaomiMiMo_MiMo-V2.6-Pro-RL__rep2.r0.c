/*
 * heat3d -- explicit 3-D heat equation relaxation on an n x n x n cube.
 *
 * Storage layout: element (i, j, k) of A lives at A[(i * n + j) * n + k],
 * i.e. the last index is the fastest varying one.  That index is therefore
 * kept in the innermost loop so that the compiler can vectorise it.
 *
 * One time step consists of two sweeps over the interior:
 *
 *   B[i][j][k] = A[i][j][k]
 *       + 0.125 * (A[i+1][j][k] - 2 * A[i][j][k] + A[i-1][j][k])
 *       + 0.125 * (A[i][j+1][k] - 2 * A[i][j][k] + A[i][j-1][k])
 *       + 0.125 * (A[i][j][k+1] - 2 * A[i][j][k] + A[i][j][k-1])
 *
 *   A[i][j][k] = the very same expression with A and B interchanged
 *
 * Only 1 <= i, j, k <= n - 2 are written; the boundary of every array stays
 * untouched, and in each sweep an array contributes its own boundary values
 * as neighbours.  A and B never overlap, so "restrict" may be used on the
 * pointers of the helper routine below.
 */

static void heat3d_sweep(double *restrict dst,
                         const double *restrict src,
                         long n)
{
    const long lim = n - 2;      /* last index of the interior region            */
    const long nn  = n * n;      /* distance between neighbouring i-planes       */
    const double w = 0.125;      /* stencil weight                               */
    const double two = 2.0;

    /*
     * Tiling: a tile reuses a bounding box of (IB + 2) x (JB + 2) x n elements
     * of "src".  IB and JB are chosen so that this box is about 512 KiB, which
     * keeps the neighbour planes/rows in the L2 cache while streaming.  The
     * tiles merely change the order in which independent points are visited,
     * so the results are bit-for-bit the same as in the plain loop nest.
     */
    long box = 65536L / n;                 /* doubles available for the box     */
    long IB, JB;
    if (box < 9) box = 9;
    IB = 4;
    if (IB > lim) IB = lim;
    JB = box / (IB + 2) - 2;
    if (JB < IB) JB = IB;
    if (JB > lim) JB = lim;

    for (long ib = 1; ib <= lim; ib += IB) {
        const long iend = (ib + IB - 1 < lim) ? ib + IB - 1 : lim;

        for (long jb = 1; jb <= lim; jb += JB) {
            const long jend = (jb + JB - 1 < lim) ? jb + JB - 1 : lim;

            for (long i = ib; i <= iend; ++i) {
                const double *plane = src + i * nn;
                const double *im1   = plane - nn;        /* plane i - 1    */
                const double *ip1   = plane + nn;        /* plane i + 1    */
                double       *dpl   = dst + i * nn;

                for (long j = jb; j <= jend; ++j) {
                    const double *cur = plane + j * n;
                    const double *lo  = im1  + j * n;    /* (i-1, j, k)    */
                    const double *hi  = ip1  + j * n;    /* (i+1, j, k)    */
                    const double *lf  = cur  - n;        /* (i, j-1, k)    */
                    const double *rg  = cur  + n;        /* (i, j+1, k)    */
                    double       *out = dpl  + j * n;

                    for (long k = 1; k <= lim; ++k) {
                        const double c = cur[k];
                        out[k] = c
                            + w * (hi[k]      - two * c + lo[k])
                            + w * (rg[k]      - two * c + lf[k])
                            + w * (cur[k + 1] - two * c + cur[k - 1]);
                    }
                }
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        heat3d_sweep(B, A, n);   /* B <- f(A) */
        heat3d_sweep(A, B, n);   /* A <- f(B) */
    }
}
