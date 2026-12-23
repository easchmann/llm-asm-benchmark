/*
 * jacobi2d - alternating 5-point Jacobi smoothing sweeps on two grids.
 *
 * A and B are n x n matrices in row-major order (element (i, j) lives at
 * index i*n + 1n + j)... (element (i,j) is at i*n + j). Both arrays are input
 * and output: each sweep starts from the values the arrays hold at that
 * moment.  Only interior points (1 <= i, j <= n-2) are ever written; the
 * border rows and columns keep their incoming values permanently.
 *
 * For every sweep, the order of the accumulated terms follows the reference
 * definition exactly (centre, left, right, down, up), so results are bitwise
 * reproducible.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* A and B are guaranteed not to overlap: allow the compiler to keep
       the two streams in registers/registers-vectorised form. */
    double * restrict a = A;
    double * restrict b = B;

    const long last = n - 2;   /* highest interior index in either dimension */

    for (long t = 0; t < tsteps; ++t) {

        /* ---- sweep 1: every interior point of B from A ----
           Each output element depends only on A, so the points may be
           visited in any order. */
        for (long i = 1; i <= last; ++i) {
            const double *am = a + (i - 1) * n;   /* row i-1 of A */
            const double *a0 = a + i * n;         /* row i   of A */
            const double *ap = a + (i + 1) * n;   /* row i+1 of A */
            double *b0 = b + i * n;               /* row i   of B */

            for (long j = 1; j <= last; ++j) {
                b0[j] = 0.2 * (a0[j] + a0[j - 1] + a0[j + 1] + ap[j] + am[j]);
            }
        }

        /* ---- sweep 2: every interior point of A from B ----
           All interior values of B have been updated above, so this sweep
           may again run in any order. */
        for (long i = 1; i <= last; ++i) {
            const double *bm = b + (i - 1) * n;   /* row i-1 of B */
            const double *b0 = b + i * n;         /* row i   of B */
            const double *bp = b + (i + 1) * n;   /* row i+1 of B */
            double *a0 = a + i * n;               /* row i   of A */

            for (long j = 1; j <= last; ++j) {
                a0[j] = 0.2 * (b0[j] + b0[j - 1] + b0[j + 1] + bp[j] + bm[j]);
            }
        }
    }
}
