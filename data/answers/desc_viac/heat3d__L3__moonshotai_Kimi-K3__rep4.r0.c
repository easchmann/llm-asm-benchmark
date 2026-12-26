/*
 * heat3d: 3D heat-equation stencil update.
 *
 * A and B are n x n x n arrays, element (i, j, k) at index
 * (i*n + j)*n + k.  Each time step performs:
 *
 *   B(i,j,k) = A(i,j,k)
 *            + 0.125 * (A(i-1,j,k) - 2*A(i,j,k) + A(i+1,j,k))
 *            + 0.125 * (A(i,j-1,k) - 2*A(i,j,k) + A(i,j+1,k))
 *            + 0.125 * (A(i,j,k-1) - 2*A(i,j,k) + A(i,j,k+1))
 *
 * and then the symmetric update from B back into A.
 * Only interior points (1 <= i, j, k <= n-2) are written;
 * boundary values remain unchanged.
 */

void heat3d(long tsteps, long n, double *A, double *B)
{
    const long nn = n * n;
    const double c = 0.125;

    for (long t = 0; t < tsteps; ++t) {
        /* Update B from A. */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                const double *a = A + (i * n + j) * n;
                double       *b = B + (i * n + j) * n;
                for (long k = 1; k < n - 1; ++k) {
                    b[k] = a[k]
                         + c * (a[k - nn] - 2.0 * a[k] + a[k + nn])
                         + c * (a[k - n ] - 2.0 * a[k] + a[k + n ])
                         + c * (a[k - 1 ] - 2.0 * a[k] + a[k + 1 ]);
                }
            }
        }

        /* Update A from B. */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                const double *b = B + (i * n + j) * n;
                double       *a = A + (i * n + j) * n;
                for (long k = 1; k < n - 1; ++k) {
                    a[k] = b[k]
                         + c * (b[k - nn] - 2.0 * b[k] + b[k + nn])
                         + c * (b[k - n ] - 2.0 * b[k] + b[k + n ])
                         + c * (b[k - 1 ] - 2.0 * b[k] + b[k + 1 ]);
                }
            }
        }
    }
}
