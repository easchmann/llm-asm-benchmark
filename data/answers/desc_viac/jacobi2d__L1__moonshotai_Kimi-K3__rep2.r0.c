/* jacobi2d: 2D Jacobi stencil iteration (5-point, coefficient 0.2).
 *
 * A and B are n x n row-major matrices. In each time step the interior
 * of B is computed from A, then the interior of A is computed from B.
 * Border rows/columns are never written.
 *
 * C11, x86-64 Linux, no SIMD intrinsics, no inline assembly.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* A and B are documented as non-overlapping; local restrict pointers
       let the compiler exploit that while keeping the required signature. */
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; ++t) {

        /* B[i][j] <- 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1]
                              + A[i+1][j] + A[i-1][j]) */
        for (long i = 1; i < n - 1; ++i) {
            const double *arow = a + i * n;
            const double *aup  = arow - n;
            const double *adn  = arow + n;
            double *brow = b + i * n;

            for (long j = 1; j < n - 1; ++j) {
                brow[j] = 0.2 * (arow[j] + arow[j - 1] + arow[j + 1]
                                 + adn[j] + aup[j]);
            }
        }

        /* A[i][j] <- 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1]
                              + B[i+1][j] + B[i-1][j]) */
        for (long i = 1; i < n - 1; ++i) {
            double *arow = a + i * n;
            const double *brow = b + i * n;
            const double *bup  = brow - n;
            const double *bdn  = brow + n;

            for (long j = 1; j < n - 1; ++j) {
                arow[j] = 0.2 * (brow[j] + brow[j - 1] + brow[j + 1]
                                 + bdn[j] + bup[j]);
            }
        }
    }
}
