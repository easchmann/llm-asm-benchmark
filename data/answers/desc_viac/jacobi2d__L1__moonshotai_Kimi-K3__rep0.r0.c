/* jacobi2d: 2D Jacobi stencil iteration.
 *
 * A and B are n x n row-major matrices.  Each time step consists of
 * two passes over the interior points:
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1]
 *                    + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1]
 *                    + B[i+1][j] + B[i-1][j])
 * Border rows and columns are never written.
 */
void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        /* Pass 1: compute interior of B from A. */
        for (long i = 1; i <= n - 2; ++i) {
            const double *a_row  = A + i * n;
            const double *a_prev = a_row - n;
            const double *a_next = a_row + n;
            double       *b_row  = B + i * n;

            for (long j = 1; j <= n - 2; ++j) {
                b_row[j] = 0.2 * (a_row[j] + a_row[j - 1] + a_row[j + 1]
                                                + a_prev[j] + a_next[j]);
            }
        }

        /* Pass 2: compute interior of A from B. */
        for (long i = 1; i <= n - 2; ++i) {
            const double *b_row  = B + i * n;
            const double *b_prev = b_row - n;
            const double *b_next = b_row + n;
            double       *a_row  = A + i * n;

            for (long j = 1; j <= n - 2; ++j) {
                a_row[j] = 0.2 * (b_row[j] + b_row[j - 1] + b_row[j + 1]
                                                + b_prev[j] + b_next[j]);
            }
        }
    }
}
