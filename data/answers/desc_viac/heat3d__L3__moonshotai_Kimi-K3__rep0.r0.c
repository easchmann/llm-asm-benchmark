/* 3D heat equation stencil (7-point Laplacian), C11.
 *
 * A and B are n x n x n arrays with the last index fastest:
 * element (i, j, k) is at index (i*n + j)*n + k.
 * Each time step updates interior points of B from A, then
 * interior points of A from B.  Boundary points are never written.
 */

/* One half-step: compute interior of dst from src.
 * src and dst must not overlap (guaranteed by the caller). */
static void heat3d_step(long n, const double *restrict src,
                        double *restrict dst)
{
    const long n2 = n * n;

    for (long i = 1; i < n - 1; i++) {
        for (long j = 1; j < n - 1; j++) {
            const long base = (i * n + j) * n;
            for (long k = 1; k < n - 1; k++) {
                const long idx = base + k;
                const double c = src[idx];
                /* Discrete second differences along the three axes */
                const double d2 =
                    (src[idx - n2] - 2.0 * c + src[idx + n2]) +
                    (src[idx - n]  - 2.0 * c + src[idx + n]) +
                    (src[idx - 1]  - 2.0 * c + src[idx + 1]);
                dst[idx] = c + 0.125 * d2;
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        heat3d_step(n, A, B);   /* B interior from A */
        heat3d_step(n, B, A);   /* A interior from B */
    }
}
