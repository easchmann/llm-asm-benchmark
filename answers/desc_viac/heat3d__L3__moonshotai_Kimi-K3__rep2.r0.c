/* heat3d.c
 *
 * 7-point 3D heat-equation stencil on n x n x n grids stored with the
 * last index fastest: element (i,j,k) is at index (i*n + j)*n + k.
 *
 * Each time step performs:
 *   B[i][j][k] = A[i][j][k]
 *              + 0.125*(A[i-1][j][k] - 2*A[i][j][k] + A[i+1][j][k])
 *              + 0.125*(A[i][j-1][k] - 2*A[i][j][k] + A[i][j+1][k])
 *              + 0.125*(A[i][j][k-1] - 2*A[i][j][k] + A[i][j][k+1])
 * for all interior points, and then the symmetric update from B into A.
 * Boundary planes (index 0 or n-1 in any dimension) are never written.
 */

/* One sweep: read src, write dst (interior points only). */
static void heat3d_sweep(long n, const double *restrict src,
                         double *restrict dst)
{
    const long nn = n * n;   /* stride of the i dimension */

    for (long i = 1; i < n - 1; ++i) {
        for (long j = 1; j < n - 1; ++j) {
            const long base = (i * n + j) * n;
            const double *restrict s = src + base;
            double *restrict d = dst + base;

            for (long k = 1; k < n - 1; ++k) {
                const double c = s[k];
                d[k] = c
                     + 0.125 * (s[k - 1]  - 2.0 * c + s[k + 1])
                     + 0.125 * (s[k - n]  - 2.0 * c + s[k + n])
                     + 0.125 * (s[k - nn] - 2.0 * c + s[k + nn]);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        heat3d_sweep(n, A, B);   /* A -> B */
        heat3d_sweep(n, B, A);   /* B -> A */
    }
}
