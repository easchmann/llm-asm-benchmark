/*
 * jacobi2d.c -- two-phase Jacobi time stepping on an n x n grid.
 *
 * A and B are n x n matrices stored row-major: element (i, j) is at index
 * i*n + j.  Both are input and output.  The border rows and columns
 * (i = 0, i = n-1, j = 0, j = n-1) are fixed boundary values and are never
 * written.  One full time step is two half steps applied to all interior
 * points 1 <= i, j <= n-2:
 *
 *     B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
 *     A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
 *
 * A and B are guaranteed never to overlap.
 */

/*
 * Write one half step:  dst[interior] <- stencil(src).
 * The two arrays do not alias, so the pointers may be restrict-qualified.
 */
static void jacobi_sweep(const double * restrict src,
                         double * restrict dst,
                         long n)
{
    const long iend = n - 1L;   /* exclusive upper bounds of the interior */
    const long jend = n - 1L;
    long i, j;

    for (i = 1L; i < iend; ++i) {
        const double * restrict cur   = src + i * n;
        const double * restrict north = cur - n;
        const double * restrict south = cur + n;
        double * restrict out = dst + i * n;

        for (j = 1L; j < jend; ++j) {
            out[j] = 0.2 * (cur[j] + cur[j - 1L] + cur[j + 1L]
                            + north[j] + south[j]);
        }
    }
}

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long t;

    for (t = 0L; t < tsteps; ++t) {
        jacobi_sweep(A, B, n);   /* A -> B */
        jacobi_sweep(B, A, n);   /* B -> A */
    }
}
