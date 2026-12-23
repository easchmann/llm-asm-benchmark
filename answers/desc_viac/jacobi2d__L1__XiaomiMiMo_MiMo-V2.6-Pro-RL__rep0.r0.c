/*
 * jacobi2d - 2D Jacobi relaxation with ping-ponging between two n x n
 * matrices stored row-major (element (i,j) at index i*n + j).
 *
 *   repeat tsteps times:
 *       B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
 *       A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
 *   for all 1 <= i,j <= n-2 (interior).  Borders are never written.
 *
 * Plain C11, no external headers required.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* Nothing to do: no interior points exist for n < 3. */
    if (n < 3 || tsteps <= 0)
        return;

    /* A and B are known not to overlap. */
    double * restrict a = A;
    double * restrict b = B;

    const long step = n;      /* row stride                     */
    const long last = n - 2;  /* last valid interior row / col  */

    for (long t = 0; t < tsteps; ++t) {

        /* ---- sweep 1: B <- stencil(A) on the interior ---- */
        {
            double * restrict brow = b + step;        /* row i = 1   */
            const double * restrict arow = a + step;  /* row i       */
            const double * restrict aupp = a;         /* row i - 1   */

            for (long i = 1; i <= last; ++i) {
                const double * restrict alow = arow + step;  /* row i + 1 */
                double * restrict bo = brow;
                const double * restrict ac = arow - 1;       /* j - 1 base */
                const double * restrict ap = arow;           /* j  */
                const double * restrict an = arow + 1;       /* j + 1 */
                const double * restrict au = aupp;
                const double * restrict ad = alow;

                for (long j = 1; j <= last; ++j) {
                    double s = ap[j] + ac[j] + an[j] + ad[j] + au[j];
                    bo[j] = 0.2 * s;
                }

                brow += step;
                arow += step;
                aupp += step;
            }
        }

        /* ---- sweep 2: A <- stencil(B) on the interior ---- */
        {
            double * restrict arow = a + step;        /* row i = 1   */
            const double * restrict brow = b + step;  /* row i       */
            const double * restrict bupp = b;         /* row i - 1   */

            for (long i = 1; i <= last; ++i) {
                const double * restrict blow = brow + step;  /* row i + 1 */
                double * restrict ao = arow;
                const double * restrict bc = brow - 1;       /* j - 1 base */
                const double * restrict bp = brow;           /* j  */
                const double * restrict bn = brow + 1;       /* j + 1 */
                const double * restrict bu = bupp;
                const double * restrict bd = blow;

                for (long j = 1; j <= last; ++j) {
                    double s = bp[j] + bc[j] + bn[j] + bd[j] + bu[j];
                    ao[j] = 0.2 * s;
                }

                arow += step;
                brow += step;
                bupp += step;
            }
        }
    }
}
