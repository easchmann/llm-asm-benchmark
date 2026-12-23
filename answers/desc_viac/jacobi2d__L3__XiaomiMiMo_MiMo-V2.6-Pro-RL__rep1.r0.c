/*
 * jacobi2d - 2D Jacobi stencil (5-point), double-buffered, half time steps.
 *
 * A and B are n x n matrices in row-major order (element (i,j) -> A[i*n + j]) and
 * hold both input and output data.  Each time step consists of two sweeps:
 *
 *     B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
 *     A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
 *
 * for 1 <= i, j <= n-2.  Border rows and columns of both matrices are fixed
 * boundary values and are never written.
 *
 * Precondition: n >= 3, tsteps >= 1, A and B do not overlap.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* Local pointers let the optimiser see that the two arrays do not
     * overlap (guaranteed by the contract), without changing the signature. */
    double *restrict a = A;
    double *restrict b = B;
    long t;
    long i;

    for (t = 0; t < tsteps; ++t) {

        /* ---- sweep 1: interior of B from the current A ------------------ */
        for (i = 1; i < n - 1; ++i) {
            double *restrict brow  = b + i * n;
            const double *restrict acur = a + i * n;
            const double *restrict aup  = a + (i - 1) * n;
            const double *restrict adn  = a + (i + 1) * n;
            long j;

            for (j = 1; j < n - 1; ++j) {
                brow[j] = 0.2 * (acur[j] +
                                 acur[j - 1] + acur[j + 1] +
                                 aup[j] + adn[j]);
            }
        }

        /* ---- sweep 2: interior of A from the new B ---------------------- */
        for (i = 1; i < n - 1; ++i) {
            double *restrict arow  = a + i * n;
            const double *restrict bcur = b + i * n;
            const double *restrict bup  = b + (i - 1) * n;
            const double *restrict bdn  = b + (i + 1) * n;
            long j;

            for (j = 1; j < n - 1; ++j) {
                arow[j] = 0.2 * (bcur[j] +
                                 bcur[j - 1] + bcur[j + 1] +
                                 bup[j] + bdn[j]);
            }
        }
        /* Rows i = 0 and i = n-1 of B, and rows 0 / n-1 of A above, are
         * boundary data and are left untouched.  Likewise for columns
         * 0 and n-1, which the loops above never index. */
    }
}
