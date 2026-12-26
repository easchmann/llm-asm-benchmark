/* heat3d.c
 *
 * 3-D heat (5/7-point Laplacian) update on an n x n x n grid.
 *
 * Memory layout: element (i, j, k) lives at index (i*n + j)*n + k,
 * i.e. the last index is the fastest varying one.
 *
 * Each time step consists of two full sweeps:
 *   1. B <- f(A)   (interior points only)
 *   2. A <- f(B)   (interior points only)
 * Boundary values of both arrays are never touched.
 */

/* Single sweep: writes every interior element of dst using the
 * corresponding 7-point stencil of src.  src and dst must not overlap.
 */
static void heat3d_sweep(const double * restrict src,
                         double * restrict dst,
                         long n)
{
    const long row   = n;
    const long plane = n * n;
    const long iend  = n - 1;

    /* Three consecutive planes of the source grid: i-1, i, i+1. */
    const double *pl = src;
    const double *pm = src + plane;
    const double *ph = src + 2 * plane;

    /* Interior rows of the destination grid start one row into plane 1. */
    double *pd = dst + plane;

    for (long i = 1; i < iend; ++i) {

        /* Three consecutive rows inside those planes: j-1, j, j+1 are
         * addressed relative to each row pointer, so the row pointers
         * themselves advance over rows j = 1 .. n-2 of each plane.       */
        const double *rl = pl + row;
        const double *rm = pm + row;
        const double *rh = ph + row;
        double *rd = pd + row;

        for (long j = 1; j < iend; ++j) {

            const double *lo = rl;   /* src[(i-1)][j][*]   */
            const double *md = rm;   /* src[i][j][*]       */
            const double *hi = rh;   /* src[(i+1)][j][*]   */

            for (long k = 1; k < iend; ++k) {
                const double c = md[k];

                rd[k] = c
                      + 0.125 * (hi[k]        - 2.0 * c + lo[k])
                      + 0.125 * (md[k + row]  - 2.0 * c + md[k - row])
                      + 0.125 * (md[k + 1]    - 2.0 * c + md[k - 1]);
            }

            lo += row;
            md += row;
            hi += row;
            rd += row;

            rl += row;
            rm += row;
            rh += row;
        }

        pl += plane;
        pm += plane;
        ph += plane;
        pd += plane;
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    if (n < 3 || tsteps < 1) {
        return;
    }

    for (long t = 0; t < tsteps; ++t) {
        heat3d_sweep(A, B, n);   /* B <- f(A) */
        heat3d_sweep(B, A, n);   /* A <- f(B) */
    }
}
