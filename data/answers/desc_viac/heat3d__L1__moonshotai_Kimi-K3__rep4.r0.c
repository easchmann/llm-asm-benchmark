/* 3D heat equation stencil.
 *
 * A and B are n x n x n arrays, element (i, j, k) at index
 * (i*n + j)*n + k.  A and B do not overlap.  Only interior
 * elements (1 <= i, j, k <= n-2) are written; boundaries are fixed.
 */

/* One Jacobi-style half step: dst interior <- stencil(src). */
static void heat3d_step(long n, long nn,
                        const double *restrict src,
                        double *restrict dst)
{
    for (long i = 1; i < n - 1; i++) {
        const long io = i * nn;
        for (long j = 1; j < n - 1; j++) {
            const long base = io + j * n;
            const double *restrict s = src + base;
            double *restrict d = dst + base;
            for (long k = 1; k < n - 1; k++) {
                const double c = s[k];
                d[k] = c
                     + 0.125 * (s[k + nn] - 2.0 * c + s[k - nn])
                     + 0.125 * (s[k + n]  - 2.0 * c + s[k - n])
                     + 0.125 * (s[k + 1]  - 2.0 * c + s[k - 1]);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    const long nn = n * n;
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; t++) {
        heat3d_step(n, nn, a, b);   /* B <- stencil(A) */
        heat3d_step(n, nn, b, a);   /* A <- stencil(B) */
    }
}
