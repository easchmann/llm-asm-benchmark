/* heat3d.c
 *
 * 3D heat-equation stencil. A and B are n x n x n arrays with the last
 * index fastest: element (i, j, k) lives at index (i*n + j)*n + k.
 * Each time step updates the interior of B from A, then the interior of
 * A from B. Boundary planes are never written.
 *
 * Plain C11, no library dependencies.
 */

/* One stencil sweep: dst(i,j,k) = src(i,j,k) + Laplacian(src)(i,j,k)
 * for all interior points; boundaries of dst are left untouched.       */
static void heat3d_step(long n, const double *restrict S,
                        double *restrict D)
{
    const long nn = n * n;
    const long end = n - 1;

    for (long i = 1; i < end; i++) {
        const long io = i * nn;
        for (long j = 1; j < end; j++) {
            const long off = io + j * n;
            const double *restrict s = S + off;
            double *restrict d = D + off;
            for (long k = 1; k < end; k++) {
                const double c = s[k];
                d[k] = 0.125 * (s[k + nn] - 2.0 * c + s[k - nn])
                     + 0.125 * (s[k + n]  - 2.0 * c + s[k - n])
                     + 0.125 * (s[k + 1]  - 2.0 * c + s[k - 1])
                     + c;
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        heat3d_step(n, A, B);   /* B <- A */
        heat3d_step(n, B, A);   /* A <- B */
    }
}
