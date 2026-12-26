/* heat3d.c
 *
 * 7-point 3D heat-equation stencil.
 *
 * A and B are n x n x n arrays, row-major with the last index fastest:
 * element (i, j, k) lives at linear index (i*n + j)*n + k.
 *
 * Each time step performs two sweeps: A -> B then B -> A.  Only interior
 * points (1 <= i, j, k <= n-2) are updated; boundary points stay fixed.
 *
 * C11, no external dependencies.
 */

/* One stencil sweep: dst[interior] = src[interior] + 0.125 * Laplacian(src).
 * dst and src must not overlap (guaranteed by the caller). */
static void heat3d_step(double *restrict dst, const double *restrict src,
                        long n)
{
    const long nn = n * n;   /* i-plane stride */

    for (long i = 1; i < n - 1; ++i) {
        for (long j = 1; j < n - 1; ++j) {
            const long base = (i * n + j) * n;
            for (long k = 1; k < n - 1; ++k) {
                const long p = base + k;
                const double c = src[p];
                dst[p] = c
                    + 0.125 * (src[p + nn] - 2.0 * c + src[p - nn])
                    + 0.125 * (src[p + n]  - 2.0 * c + src[p - n])
                    + 0.125 * (src[p + 1]  - 2.0 * c + src[p - 1]);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        heat3d_step(B, A, n);   /* A -> B */
        heat3d_step(A, B, n);   /* B -> A */
    }
}
