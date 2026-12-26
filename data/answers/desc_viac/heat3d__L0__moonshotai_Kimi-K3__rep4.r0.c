/* heat3d.c
 *
 * 3D 7-point heat stencil iterated over a given number of time steps.
 *
 * A and B are n x n x n arrays, row-major with the last index fastest:
 *   element (i, j, k) is at index ((i * n) + j) * n + k.
 *
 * Only interior points (1 <= i, j, k <= n-2) are updated; the boundary
 * planes remain fixed at their initial values.  A and B do not overlap.
 */

void heat3d(long tsteps, long n, double *A, double *B)
{
    /* Local restrict-qualified copies: the caller guarantees that A and B
     * do not alias, which lets the compiler optimize the inner loops. */
    double *restrict a = A;
    double *restrict b = B;

    const long nn = n * n;   /* stride between successive i-planes */

    for (long t = 0; t < tsteps; t++) {

        /* Compute B's interior from A. */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                const long base = (i * n + j) * n;
                for (long k = 1; k < n - 1; k++) {
                    const long c = base + k;
                    b[c] = 0.125 * (a[c + nn] - 2.0 * a[c] + a[c - nn])
                         + 0.125 * (a[c + n]  - 2.0 * a[c] + a[c - n])
                         + 0.125 * (a[c + 1]  - 2.0 * a[c] + a[c - 1])
                         + a[c];
                }
            }
        }

        /* Compute A's interior from the freshly computed B. */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                const long base = (i * n + j) * n;
                for (long k = 1; k < n - 1; k++) {
                    const long c = base + k;
                    a[c] = 0.125 * (b[c + nn] - 2.0 * b[c] + b[c - nn])
                         + 0.125 * (b[c + n]  - 2.0 * b[c] + b[c - n])
                         + 0.125 * (b[c + 1]  - 2.0 * b[c] + b[c - 1])
                         + b[c];
                }
            }
        }
    }
}
