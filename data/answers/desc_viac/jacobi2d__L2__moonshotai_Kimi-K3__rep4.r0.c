/*
 * jacobi2d - 5-point Jacobi stencil on the interior of two n x n
 * row-major matrices.
 *
 * For each of tsteps steps:
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1]
 *                     + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1]
 *                     + B[i+1][j] + B[i-1][j])
 * Border rows/columns are never written.
 *
 * C11, no external dependencies.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* The caller guarantees A and B do not overlap; local restrict
       pointers let the compiler exploit that without changing the
       function's signature. */
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; ++t) {

        /* B <- stencil(A) on the interior */
        for (long i = 1; i < n - 1; ++i) {
            const double *restrict a_up   = a + (i - 1) * n;
            const double *restrict a_mid  = a + i * n;
            const double *restrict a_down = a + (i + 1) * n;
            double *restrict b_row = b + i * n;

            for (long j = 1; j < n - 1; ++j) {
                b_row[j] = 0.2 * (a_mid[j] + a_mid[j - 1] + a_mid[j + 1]
                                  + a_down[j] + a_up[j]);
            }
        }

        /* A <- stencil(B) on the interior */
        for (long i = 1; i < n - 1; ++i) {
            const double *restrict b_up   = b + (i - 1) * n;
            const double *restrict b_mid  = b + i * n;
            const double *restrict b_down = b + (i + 1) * n;
            double *restrict a_row = a + i * n;

            for (long j = 1; j < n - 1; ++j) {
                a_row[j] = 0.2 * (b_mid[j] + b_mid[j - 1] + b_mid[j + 1]
                                  + b_down[j] + b_up[j]);
            }
        }
    }
}
