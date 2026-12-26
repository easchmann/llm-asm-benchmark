/* Heat3D stencil: 7-point Laplacian relaxation on n x n x n grids.
 * Storage: (i, j, k) is at index (i*n + j)*n + k.
 * Boundaries are fixed; only interior points are updated.
 * Each timestep performs two passes: A -> B, then B -> A.
 */

void heat3d(long tsteps, long n, double *A, double *B)
{
    /* A and B are guaranteed not to overlap; telling the compiler
     * enables better optimization (vectorization, hoisting). */
    double *restrict a = A;
    double *restrict b = B;

    const long nn = n * n;   /* stride between i-planes */

    for (long t = 0; t < tsteps; ++t) {

        /* pass 1: compute B from A */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long base = (i * n + j) * n;
                for (long k = 1; k < n - 1; ++k) {
                    long idx = base + k;
                    b[idx] = a[idx]
                        + 0.125 * (a[idx + nn] - 2.0 * a[idx] + a[idx - nn])
                        + 0.125 * (a[idx + n]  - 2.0 * a[idx] + a[idx - n])
                        + 0.125 * (a[idx + 1]  - 2.0 * a[idx] + a[idx - 1]);
                }
            }
        }

        /* pass 2: compute A from B (same stencil, roles swapped) */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long base = (i * n + j) * n;
                for (long k = 1; k < n - 1; ++k) {
                    long idx = base + k;
                    a[idx] = b[idx]
                        + 0.125 * (b[idx + nn] - 2.0 * b[idx] + b[idx - nn])
                        + 0.125 * (b[idx + n]  - 2.0 * b[idx] + b[idx - n])
                        + 0.125 * (b[idx + 1]  - 2.0 * b[idx] + b[idx - 1]);
                }
            }
        }
    }
}
