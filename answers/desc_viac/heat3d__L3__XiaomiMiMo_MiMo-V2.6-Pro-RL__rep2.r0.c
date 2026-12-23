/* heat3d.c
 *
 * 3D explicit heat equation stencil.
 *
 * Memory layout: element (i, j, k) of an n x n x n array is stored at
 * index ((i * n) + j) * n + k, i.e. k is the fastest varying index.
 *
 * Each of the `tsteps` iterations performs two stencil sweeps:
 *     B[i][j][k] = A[i][j][k] + 0.125 * (second difference of A along i, j and k)
 * over the interior points (1 <= i, j, k <= n-2), followed by the
 * same update of A from B.  Boundary values are never written.
 */

void heat3d(long tsteps, long n, double *A, double *B)
{
    double * __restrict a = A;
    double * __restrict b = B;

    const long sj   = n;          /* stride for the j index      */
    const long si   = n * n;      /* stride for the i index      */
    const long lim  = n - 1;      /* exclusive bound for i, j, k */
    const double w  = 0.125;
    const double c6 = 6.0;

    for (long t = 0; t < tsteps; ++t) {

        /* ---------------- sweep 1 : A -> B ---------------- */
        for (long i = 1; i < lim; ++i) {
            const double *arow = a + i * si;
            const double *adm  = arow - si;          /* plane i-1 */
            const double *adp  = arow + si;          /* plane i+1 */
            double       *brow = b + i * si;

            for (long j = 1; j < lim; ++j) {
                const double *ar  = arow + j * sj;            /* row (i,j)   */
                const double *ajm = arow + (j - 1) * sj;      /* row (i,j-1) */
                const double *ajp = arow + (j + 1) * sj;      /* row (i,j+1) */
                const double *aim = adm  + j * sj;            /* row (i-1,j) */
                const double *aip = adp  + j * sj;            /* row (i+1,j) */
                double       *br  = brow + j * sj;

                for (long k = 1; k < lim; ++k) {
                    const double v = ar[k];
                    const double d =
                        (aim[k] + aip[k]) +
                        (ajm[k] + ajp[k]) +
                        (ar[k - 1] + ar[k + 1]) - c6 * v;
                    br[k] = v + w * d;
                }
            }
        }

        /* ---------------- sweep 2 : B -> A ---------------- */
        for (long i = 1; i < lim; ++i) {
            const double *brow = b + i * si;
            const double *bdm  = brow - si;          /* plane i-1 */
            const double *bdp  = brow + si;          /* plane i+1 */
            double       *arow = a + i * si;

            for (long j = 1; j < lim; ++j) {
                const double *br  = brow + j * sj;            /* row (i,j)   */
                const double *bjm = brow + (j - 1) * sj;      /* row (i,j-1) */
                const double *bjp = brow + (j + 1) * sj;      /* row (i,j+1) */
                const double *bim = bdm  + j * sj;            /* row (i-1,j) */
                const double *bip = bdp  + j * sj;            /* row (i+1,j) */
                double       *ar  = arow + j * sj;

                for (long k = 1; k < lim; ++k) {
                    const double v = br[k];
                    const double d =
                        (bim[k] + bip[k]) +
                        (bjm[k] + bjp[k]) +
                        (br[k - 1] + br[k + 1]) - c6 * v;
                    ar[k] = v + w * d;
                }
            }
        }
    }
}
