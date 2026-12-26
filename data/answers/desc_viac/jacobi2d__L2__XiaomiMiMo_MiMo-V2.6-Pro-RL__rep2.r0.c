/* jacobi2d --- tsteps steps of a 5-point Jacobi stencil on an n x n grid.
 *
 * Memory layout: A and B are n x n, row-major (element (i,j) -> i*n + j).
 * The border rows/columns are fixed boundary values and are never written.
 *
 * Per step (interior points 1 <= i,j <= n-2):
 *     B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *     A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 *
 * The second update reads B values that were produced in the first update.
 * Because row r of B only needs rows r-1, r, r+1 of A, and row r of A only
 * needs rows r-1, r, r+1 of B, the step is structured as
 *
 *     B row 1 ; B row 2 ;  ( A row i ; B row i+2 )  ;  A row last
 *
 * Every B row is produced before the first A row that consumes it, and every
 * A row is produced only after all B rows that consumed it have been made.
 * This yields bitwise-identical results to the plain "all of B, then all of A"
 * formulation while keeping recent rows in cache and roughly halving memory
 * traffic.  A and B are known not to overlap (given), which is expressed with
 * restrict on the two base pointers so the compiler may vectorise the sweeps.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;          /* n x n, row-major */
    double *restrict b = B;          /* n x n, row-major */

    const long last = n - 2;         /* last interior row / column index */
    long i, j, t;

    for (t = 0; t < tsteps; ++t) {

        /* ---- B row 1, from A rows 0, 1, 2 ---- */
        {
            double *ob = b + n;
            const double *c = a + n;
            const double *up = a;
            const double *dn = a + 2 * n;
            for (j = 1; j <= last; ++j)
                ob[j] = 0.2 * (c[j] + c[j - 1] + c[j + 1] + dn[j] + up[j]);
        }

        /* ---- B row 2, from A rows 1, 2, 3 (only if it is interior) ---- */
        if (last >= 2) {
            double *ob = b + 2 * n;
            const double *c = a + 2 * n;
            const double *up = a + n;
            const double *dn = a + 3 * n;
            for (j = 1; j <= last; ++j)
                ob[j] = 0.2 * (c[j] + c[j - 1] + c[j + 1] + dn[j] + up[j]);
        }

        /* ---- alternate: A row i (needs B rows i-1,i,i+1), then B row i+2 ---- */
        for (i = 1; i <= last - 1; ++i) {

            {   /* A row i from B rows i-1, i, i+1 */
                double *oa = a + i * n;
                const double *c = b + i * n;
                const double *up = b + (i - 1) * n;
                const double *dn = b + (i + 1) * n;
                for (j = 1; j <= last; ++j)
                    oa[j] = 0.2 * (c[j] + c[j - 1] + c[j + 1] + dn[j] + up[j]);
            }

            if (i + 2 <= last) {   /* B row i+2 from A rows i+1, i+2, i+3 */
                double *ob = b + (i + 2) * n;
                const double *c = a + (i + 2) * n;
                const double *up = a + (i + 1) * n;
                const double *dn = a + (i + 3) * n;
                for (j = 1; j <= last; ++j)
                    ob[j] = 0.2 * (c[j] + c[j - 1] + c[j + 1] + dn[j] + up[j]);
            }
        }

        /* ---- A row last, from B rows last-1, last, last+1 ---- */
        {
            double *oa = a + last * n;
            const double *c = b + last * n;
            const double *up = b + (last - 1) * n;
            const double *dn = b + (last + 1) * n;
            for (j = 1; j <= last; ++j)
                oa[j] = 0.2 * (c[j] + c[j - 1] + c[j + 1] + dn[j] + up[j]);
        }
    }
}
