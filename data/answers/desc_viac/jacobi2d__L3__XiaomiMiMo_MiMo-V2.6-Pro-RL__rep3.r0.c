/* 2-D, 5-point Jacobi iteration (PolyBench "jacobi-2d" semantics).
 *
 * Memory layout: A and B are n x n matrices in row-major order, so element
 * (i, j) of a matrix M is M[i*n + j].
 *
 * One timestep = two sweeps:
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * for 1 <= i, j <= n-2.  The border rows and columns of both matrices are
 * never written.  A and B are distinct (non-overlapping) storage.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* The two matrices do not overlap, so we may tell the compiler that
     * accesses through `a` and accesses through `b` never alias. */
    double * restrict a = A;
    double * restrict b = B;

    const long inner = n - 1;   /* interior indices run from 1 to n-2 */
    long t, i, j;

    for (t = 0; t < tsteps; ++t) {

        /* Sweep 1: B <- stencil of A */
        for (i = 1; i < inner; ++i) {
            double * bor = b + i * n;          /* output row of B */
            const double * am = a + (i - 1) * n;
            const double * ac = a + i * n;
            const double * ap = a + (i + 1) * n;

            for (j = 1; j < inner; ++j) {
                bor[j] = 0.2 * (ac[j] + ac[j - 1] + ac[j + 1] + ap[j] + am[j]);
            }
        }

        /* Sweep 2: A <- stencil of B */
        for (i = 1; i < inner; ++i) {
            double * aor = a + i * n;          /* output row of A */
            const double * bm = b + (i - 1) * n;
            const double * bc = b + i * n;
            const double * bp = b + (i + 1) * n;

            for (j = 1; j < inner; ++j) {
                aor[j] = 0.2 * (bc[j] + bc[j - 1] + bc[j + 1] + bp[j] + bm[j]);
            }
        }
    }
}
