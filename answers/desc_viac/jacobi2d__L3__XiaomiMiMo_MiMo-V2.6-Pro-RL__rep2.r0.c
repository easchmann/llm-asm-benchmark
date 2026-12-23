/*
 * jacobi2d.c
 *
 * Two-dimensional Jacobi relaxation (two half-steps per time step).
 *
 * A and B are n x n matrices in row-major order (element (i,j) at i*n + j).
 * They are both input and output; the border rows/columns are fixed boundary
 * values and are never modified.  The two arrays do not overlap.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* The arrays do not overlap: declare restricted local pointers so the
       compiler may vectorise the inner loops without aliasing checks. */
    double * restrict a = A;
    double * restrict b = B;

    const long n1 = n - 1;      /* last interior index */
    long t, i, j;

    for (t = 0; t < tsteps; ++t) {

        /* Half-step 1: B <- 0.2*(A[i][j] + A[i][j-1] + A[i][j+1]
                                   + A[i-1][j] + A[i+1][j])                */
        for (i = 1; i < n1; ++i) {
            double * brow = b + i * n;
            const double * arow = a + i * n;
            const double * aup  = arow - n;
            const double * adn  = arow + n;

            for (j = 1; j < n1; ++j) {
                brow[j] = 0.2 * (arow[j] + arow[j-1] + arow[j+1] +
                                 aup[j]  + adn[j]);
            }
        }

        /* Half-step 2: A <- 0.2*(B[i][j] + B[i][j-1] + B[i][j+1]
                                   + B[i-1][j] + B[i+1][j])                */
        for (i = 1; i < n1; ++i) {
            double * arow = a + i * n;
            const double * brow = b + i * n;
            const double * bup  = brow - n;
            const double * bdn  = brow + n;

            for (j = 1; j < n1; ++j) {
                arow[j] = 0.2 * (brow[j] + brow[j-1] + brow[j+1] +
                                 bup[j]  + bdn[j]);
            }
        }
    }
}
