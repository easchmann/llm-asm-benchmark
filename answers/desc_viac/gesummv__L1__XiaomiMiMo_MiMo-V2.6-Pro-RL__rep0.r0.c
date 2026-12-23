/*
 * gesummv:  y = alpha * (A * x) + beta * (B * x)
 *
 * A and B are n x n, row-major (element (i,j) at i*n + j).
 * tmp, x, y have n elements.
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = sum_j B[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * y[i]
 *
 * tmp is used as scratch (its final contents are unspecified); y holds the
 * partial B*x sums before the final combination is applied in place.
 *
 * The summation order over j is strictly left-to-right in every row, so the
 * floating point results match a plain scalar reference implementation.
 */

#define ROW_BLOCK 32
#define COL_BLOCK 256

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    /* The arrays are guaranteed non-overlapping, so restrict is legal. */
    const double * restrict Ar = A;
    const double * restrict Br = B;
    double * restrict tmpr = tmp;
    double * restrict yr = y;
    const double * restrict xr = x;

    long ii, jj, i, j;

    for (ii = 0; ii < n; ii += ROW_BLOCK) {
        long i_end = ii + ROW_BLOCK;
        if (i_end > n) {
            i_end = n;
        }

        /* Zero the accumulators for this row block. */
        for (i = ii; i < i_end; ++i) {
            tmpr[i] = 0.0;
            yr[i] = 0.0;
        }

        /* Sweep the columns in tiles so the x tile stays in cache
         * while A's and B's rows stream through. */
        for (jj = 0; jj < n; jj += COL_BLOCK) {
            long j_end = jj + COL_BLOCK;
            if (j_end > n) {
                j_end = n;
            }

            for (i = ii; i < i_end; ++i) {
                const double * restrict Ai = Ar + i * n;
                const double * restrict Bi = Br + i * n;
                double s = tmpr[i];   /* running sum of A[i][*] * x[*] */
                double t = yr[i];     /* running sum of B[i][*] * x[*] */

                for (j = jj; j < j_end; ++j) {
                    double xv = xr[j];
                    s += Ai[j] * xv;
                    t += Bi[j] * xv;
                }

                tmpr[i] = s;
                yr[i] = t;
            }
        }

        /* y[i] = alpha * tmp[i] + beta * y[i] */
        for (i = ii; i < i_end; ++i) {
            yr[i] = alpha * tmpr[i] + beta * yr[i];
        }
    }
}
