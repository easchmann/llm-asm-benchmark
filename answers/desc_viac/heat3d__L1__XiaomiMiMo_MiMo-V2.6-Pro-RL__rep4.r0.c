/*
 * heat3d.c -- double-buffered 3-D heat-equation (Jacobi) stencil.
 *
 * A and B are n x n x n arrays of doubles with the last index running
 * fastest: element (i, j, k) lives at index (i*n + j)*n + k.
 *
 * One time step consists of two sweeps
 *
 *   B <- update of A     (interior points only)
 *   A <- update of B     (interior points only)
 *
 * and this is repeated tsteps times.  Border points are never written and
 * therefore stay fixed for the whole run; they are only used as neighbour
 * data.
 *
 * Each sweep walks over the grid plane by plane (i outermost, k innermost)
 * so that all memory access is streaming and the innermost loop is unit
 * stride.  Pointers with the "restrict" qualifier tell the compiler that
 * source and destination never overlap, which allows GCC to vectorise the
 * innermost loop at -O3.
 *
 * The formula is written exactly as specified
 *
 *   d = c + 0.125*(u - 2c + w) + 0.125*(v - 2c + x) + 0.125*(y - 2c + z)
 *
 * with the same left-to-right evaluation order for every point, so the
 * results are bit-identical to the naive reference implementation.
 */

static void heat3d_sweep(long n,
                         const double * restrict src,
                         double       * restrict dst)
{
    const size_t row   = (size_t)n;                 /* (i,j,*)   -> (i,j+1,*) */
    const size_t pln   = (size_t)n * (size_t)n;     /* (i,*,*)   -> (i+1,*,*) */
    const long   klast = n - 1;                     /* k = 1 .. n-2          */

    for (long i = 1; i < n - 1; ++i) {
        const double *mid = src + (size_t)i * pln;
        double       *out = dst + (size_t)i * pln;

        for (long j = 1; j < n - 1; ++j) {
            const double *row_j  = mid + (size_t)j * row;   /* (i,   j,   *) */
            const double *row_jm = row_j - row;             /* (i,   j-1, *) */
            const double *row_jp = row_j + row;             /* (i,   j+1, *) */
            const double *row_im = row_j - pln;             /* (i-1, j,   *) */
            const double *row_ip = row_j + pln;             /* (i+1, j,   *) */
            double       *dst_j  = out + (size_t)j * row;

            for (long k = 1; k < klast; ++k) {
                const double c  = row_j[k];
                /* 2.0*c is exact, so caching it is rounding-identical. */
                const double c2 = 2.0 * c;

                dst_j[k] = c
                         + 0.125 * ((row_ip[k] - c2) + row_im[k])
                         + 0.125 * ((row_jp[k] - c2) + row_jm[k])
                         + 0.125 * ((row_j[k + 1] - c2) + row_j[k - 1]);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        heat3d_sweep(n, A, B);   /* B <- update of A */
        heat3d_sweep(n, B, A);   /* A <- update of B */
    }
}
