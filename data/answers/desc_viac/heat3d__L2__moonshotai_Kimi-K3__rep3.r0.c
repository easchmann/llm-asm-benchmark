/* heat3d.c
 *
 * Explicit 3-D heat-equation stencil.
 *
 * A and B are n x n x n arrays stored with the last index fastest:
 * element (i, j, k) is at index ((i * n) + j) * n + k.
 *
 * Each time step computes, on the interior points 1 <= i,j,k <= n-2,
 *
 *     B = A + 0.125 * (D_i A + D_j A + D_k A)
 *     A = B + 0.125 * (D_i B + D_j B + D_k B)
 *
 * where D_i A = A_{i+1,j,k} - 2 A_{i,j,k} + A_{i-1,j,k}, etc.
 * Boundary elements are read but never written.
 */

void heat3d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;
    double *restrict b = B;
    const long nn = n * n; /* stride between consecutive i-planes */

    for (long t = 0; t < tsteps; ++t) {
        /* B <- A + 0.125 * (D_i A + D_j A + D_k A) */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                const long row = (i * n + j) * n;
                for (long k = 1; k < n - 1; ++k) {
                    const long p = row + k;
                    const double c = a[p];
                    b[p] = c + 0.125 * ((a[p + nn] - 2.0 * c + a[p - nn])
                                      + (a[p + n]  - 2.0 * c + a[p - n])
                                      + (a[p + 1]  - 2.0 * c + a[p - 1]));
                }
            }
        }

        /* A <- B + 0.125 * (D_i B + D_j B + D_k B) */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                const long row = (i * n + j) * n;
                for (long k = 1; k < n - 1; ++k) {
                    const long p = row + k;
                    const double c = b[p];
                    a[p] = c + 0.125 * ((b[p + nn] - 2.0 * c + b[p - nn])
                                      + (b[p + n]  - 2.0 * c + b[p - n])
                                      + (b[p + 1]  - 2.0 * c + b[p - 1]));
                }
            }
        }
    }
}
