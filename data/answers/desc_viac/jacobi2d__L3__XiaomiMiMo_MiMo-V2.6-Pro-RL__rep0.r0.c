/* jacobi2d: iterated 5-point Jacobi averaging on two n x n matrices.
 *
 * Memory layout: A and B are n x n, row-major, element (i,j) at i*n + j.
 * Border rows/columns are fixed boundary values and are never modified.
 *
 * Each of the tsteps iterations performs two half-steps:
 *   1) interior B <- 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
 *   2) interior A <- 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
 * A and B do not overlap, so the two half-steps can be done as separate passes.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    const long n1 = n - 1;   /* last valid interior row/column index is n-2 */

    for (long t = 0; t < tsteps; ++t) {

        /* ----- half-step 1: A -> B ----- */
        {
            const double *Arow = A + n;   /* row i = 1 */
            double       *Brow = B + n;

            for (long i = 1; i < n1; ++i) {
                const double *Aup = Arow - n;
                const double *Adn = Arow + n;

                for (long j = 1; j < n1; ++j) {
                    double s = Arow[j] + Arow[j - 1] + Arow[j + 1]
                             + Aup[j] + Adn[j];
                    Brow[j] = 0.2 * s;
                }

                Arow += n;
                Brow += n;
            }
        }

        /* ----- half-step 2: B -> A ----- */
        {
            const double *Brow = B + n;   /* row i = 1 */
            double       *Arow = A + n;

            for (long i = 1; i < n1; ++i) {
                const double *Bup = Brow - n;
                const double *Bdn = Brow + n;

                for (long j = 1; j < n1; ++j) {
                    double s = Brow[j] + Brow[j - 1] + Brow[j + 1]
                             + Bup[j] + Bdn[j];
                    Arow[j] = 0.2 * s;
                }

                Brow += n;
                Arow += n;
            }
        }
    }
}
