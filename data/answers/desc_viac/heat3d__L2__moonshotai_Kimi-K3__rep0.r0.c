/*
 * heat3d.c
 *
 * 3-D heat equation stencil (7-point, explicit).
 *
 * A and B are n x n x n arrays, element (i,j,k) at index (i*n + j)*n + k.
 * Each time step performs two sweeps over the interior points
 * (1 <= i,j,k <= n-2):
 *
 *   B = A + 0.125 * (D_i A + D_j A + D_k A)
 *   A = B + 0.125 * (D_i B + D_j B + D_k B)
 *
 * where D_i A = A_{i+1,j,k} - 2*A_{i,j,k} + A_{i-1,j,k}, etc.
 * Boundary planes are never written.
 */

void heat3d(long tsteps, long n, double *A, double *B)
{
    /* A and B are guaranteed not to overlap; restrict lets the
       compiler optimize the stencil sweeps. */
    double *restrict a = A;
    double *restrict b = B;

    const long nn = n * n;   /* stride between i-planes  */
    const long m  = n - 1;   /* interior upper bound     */

    for (long t = 0; t < tsteps; ++t) {

        /* Sweep 1: update B from A */
        for (long i = 1; i < m; ++i) {
            for (long j = 1; j < m; ++j) {
                const long base = (i * n + j) * n;
                for (long k = 1; k < m; ++k) {
                    const long idx = base + k;
                    b[idx] = a[idx]
                           + 0.125 * (a[idx + nn] + a[idx - nn]
                                    + a[idx + n]  + a[idx - n]
                                    + a[idx + 1]  + a[idx - 1]
                                    - 6.0 * a[idx]);
                }
            }
        }

        /* Sweep 2: update A from B */
        for (long i = 1; i < m; ++i) {
            for (long j = 1; j < m; ++j) {
                const long base = (i * n + j) * n;
                for (long k = 1; k < m; ++k) {
                    const long idx = base + k;
                    a[idx] = b[idx]
                           + 0.125 * (b[idx + nn] + b[idx - nn]
                                    + b[idx + n]  + b[idx - n]
                                    + b[idx + 1]  + b[idx - 1]
                                    - 6.0 * b[idx]);
                }
            }
        }
    }
}
