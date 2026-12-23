/*
 * jacobi2d - tsteps 5-point Jacobi sweeps applied to two n x n matrices.
 *
 * Row-major layout: element (i,j) of a matrix lives at index i*n + j.
 * Only the interior 1 <= i,j <= n-2 is written; the border values are kept.
 * A and B do not overlap and are both read and written.
 *
 * Per time step:
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 *
 * The second sweep sees the B just produced by the first sweep; the B sweep of
 * the next step in turn sees the freshly updated A.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* The two matrices never overlap; telling the compiler lets the inner
       loops be vectorised.  All accesses below go through these two (or
       through pointers derived from them), which is exactly what "restrict"
       requires. */
    double * restrict a = A;
    double * restrict b = B;

    const long last = n - 1;
    long t, i, j;

    for (t = 0; t < tsteps; ++t) {

        /* ---- sweep 1: complete B from A ---- */
        for (i = 1; i < last; ++i) {
            double       *br = b + i * n;         /* row i of B */
            const double *r0 = a + (i - 1) * n;   /* row i-1 of A */
            const double *r1 = a + i * n;         /* row i   of A */
            const double *r2 = a + (i + 1) * n;   /* row i+1 of A */

            for (j = 1; j < last; ++j) {
                br[j] = 0.2 * (r1[j] + r1[j-1] + r1[j+1] + r2[j] + r0[j]);
            }
        }

        /* ---- sweep 2: complete A from B ---- */
        for (i = 1; i < last; ++i) {
            double       *ar = a + i * n;         /* row i of A */
            const double *r0 = b + (i - 1) * n;   /* row i-1 of B */
            const double *r1 = b + i * n;         /* row i   of B */
            const double *r2 = b + (i + 1) * n;   /* row i+1 of B */

            for (j = 1; j < last; ++j) {
                ar[j] = 0.2 * (r1[j] + r1[j-1] + r1[j+1] + r2[j] + r0[j]);
            }
        }
    }
}
