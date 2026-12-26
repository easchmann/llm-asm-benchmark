/* 3D heat stencil (7-point), C11.

 * Arrays are n x n x n with the last index fastest:
 * element (i, j, k) is at index (i*n + j)*n + k.
 * Only interior points (1 <= i, j, k <= n-2) are updated;
 * boundary values stay unchanged in both arrays.
 */

/* One Jacobi-style sweep: write dst's interior from src. */
static void heat3d_step(long n, double *restrict dst,
                        const double *restrict src)
{
    const long plane = n * n;

    for (long i = 1; i < n - 1; ++i) {
        const double *spl = src + i * plane;
        double *dpl = dst + i * plane;

        for (long j = 1; j < n - 1; ++j) {
            const double *srow = spl + j * n;
            double *drow = dpl + j * n;

            for (long k = 1; k < n - 1; ++k) {
                const double c = srow[k];
                drow[k] = c + 0.125 * ((srow[k - 1]     - 2.0 * c + srow[k + 1])
                                     + (srow[k - n]     - 2.0 * c + srow[k + n])
                                     + (srow[k - plane] - 2.0 * c + srow[k + plane]));
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        heat3d_step(n, B, A);   /* A -> B */
        heat3d_step(n, A, B);   /* B -> A */
    }
}
/* call-id: 340737 */
