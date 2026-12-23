/*
 * jacobi2d — two-phase Jacobi relaxation on two n x n grids.
 *
 * Memory layout (row-major): element (i, j) of a grid lives at index i*n + j.
 * Both grids are input and output; the boundary rows/columns of both grids are
 * never written.  Per time step the two sweeps are strictly sequential: the
 * whole interior of B is produced from A before A is updated from the new B.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* Local aliases: A and B are disjoint, so the restrict qualifiers let the
     * compiler see that reads of one grid cannot alias stores to the other. */
    double *restrict a = A;
    double *restrict b = B;

    if (tsteps < 1 || n < 3) {
        return;                     /* no interior points / nothing to do */
    }

    for (long t = 0; t < tsteps; ++t) {

        /* Sweep 1: B[i][j] <- 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1]
         *                            + A[i+1][j] + A[i-1][j])                */
        {
            double *b_row = b + n;
            const double *a_up  = a;
            const double *a_row = a + n;
            const double *a_dn  = a + 2 * n;

            for (long i = 1; i < n - 1; ++i) {
                for (long j = 1; j < n - 1; ++j) {
                    b_row[j] = 0.2 * (a_row[j] +
                                      a_row[j - 1] +
                                      a_row[j + 1] +
                                      a_dn[j] +
                                      a_up[j]);
                }
                b_row += n;
                a_up  += n;
                a_row += n;
                a_dn  += n;
            }
        }

        /* Sweep 2: A[i][j] <- 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1]
         *                            + B[i+1][j] + B[i-1][j])                */
        {
            double *a_row = a + n;
            const double *b_up  = b;
            const double *b_row = b + n;
            const double *b_dn  = b + 2 * n;

            for (long i = 1; i < n - 1; ++i) {
                for (long j = 1; j < n - 1; ++j) {
                    a_row[j] = 0.2 * (b_row[j] +
                                      b_row[j - 1] +
                                      b_row[j + 1] +
                                      b_dn[j] +
                                      b_up[j]);
                }
                a_row += n;
                b_up  += n;
                b_row += n;
                b_dn  += n;
            }
        }
    }
}
