/*
 * 2-D Jacobi stencil (5-point), alternating between arrays A and B.
 *
 * Both matrices are n x n, stored row-major.  Only interior points
 * (1 <= i, j <= n-2) are updated; border values remain unchanged.
 *
 * Plain C11, no intrinsics, no inline assembly.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* A and B are guaranteed not to overlap; local restrict-qualified
       pointers let the compiler vectorize the inner loops. */
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; ++t) {
        /* Compute B from A. */
        for (long i = 1; i < n - 1; ++i) {
            const double *restrict aup   = a + (i - 1) * n;
            const double *restrict acur  = a + i * n;
            const double *restrict adown = a + (i + 1) * n;
            double *restrict brow        = b + i * n;

            for (long j = 1; j < n - 1; ++j)
                brow[j] = 0.2 * (acur[j] + acur[j - 1] + acur[j + 1]
                                 + adown[j] + aup[j]);
        }

        /* Compute A from B. */
        for (long i = 1; i < n - 1; ++i) {
            const double *restrict bup   = b + (i - 1) * n;
            const double *restrict bcur  = b + i * n;
            const double *restrict bdown = b + (i + 1) * n;
            double *restrict arow        = a + i * n;

            for (long j = 1; j < n - 1; ++j)
                arow[j] = 0.2 * (bcur[j] + bcur[j - 1] + bcur[j + 1]
                                 + bdown[j] + bup[j]);
        }
    }
}
