/*
 * jacobi2d.c
 *
 * 2D Jacobi stencil: each time step updates the interior of B from A
 * and then the interior of A from B, using the 5-point average with
 * weight 0.2.  A and B are n x n row-major matrices; border rows and
 * columns are fixed boundary values and are never written.
 *
 * C11, no external dependencies.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* The caller guarantees A and B do not overlap; communicate this
     * to the optimizer without changing the declared signature. */
    double *restrict Ar = A;
    double *restrict Br = B;

    for (long t = 0; t < tsteps; t++) {

        /* B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1]
         *                  + A[i+1][j] + A[i-1][j]) */
        for (long i = 1; i < n - 1; i++) {
            const double *a_center = Ar + i * n;
            const double *a_up     = Ar + (i - 1) * n;
            const double *a_down   = Ar + (i + 1) * n;
            double       *b_out    = Br + i * n;

            for (long j = 1; j < n - 1; j++)
                b_out[j] = 0.2 * (a_center[j]
                                  + a_center[j - 1]
                                  + a_center[j + 1]
                                  + a_down[j]
                                  + a_up[j]);
        }

        /* A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1]
         *                  + B[i+1][j] + B[i-1][j]) */
        for (long i = 1; i < n - 1; i++) {
            double       *a_out    = Ar + i * n;
            const double *b_center = Br + i * n;
            const double *b_up     = Br + (i - 1) * n;
            const double *b_down   = Br + (i + 1) * n;

            for (long j = 1; j < n - 1; j++)
                a_out[j] = 0.2 * (b_center[j]
                                  + b_center[j - 1]
                                  + b_center[j + 1]
                                  + b_down[j]
                                  + b_up[j]);
        }
    }
}
