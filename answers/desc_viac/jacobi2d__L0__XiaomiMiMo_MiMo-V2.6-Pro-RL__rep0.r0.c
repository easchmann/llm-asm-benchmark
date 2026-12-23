/*
 * jacobi2d -- two-phase Jacobi relaxation on an n x n row-major grid.
 *
 * A and B are n x n matrices (element (i,j) at index i*n + j).  Each time
 * step first recomputes the interior of B from A and then the interior of
 * A from B, using a 5-point stencil scaled by 0.2.  Border rows/columns of
 * both arrays are boundary values and are never written.  A and B do not
 * overlap.
 *
 * Layout of the inner loops: three source rows ("u", "c", "d") and one
 * destination row ("o") are streamed with monotonically increasing row
 * pointers, so every sweep touches each element with unit stride and a
 * working set of four rows.  The two arrays never alias, which is asserted
 * to the compiler through the local restrict pointers.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    double * restrict a = A;
    double * restrict b = B;

    const long iend = n - 1;
    const long jend = n - 1;

    for (long t = 0; t < tsteps; ++t) {

        /* Phase 1: B <- stencil(A). */
        {
            const double *u = a;          /* A row i-1 */
            const double *c = a + n;      /* A row i   */
            const double *d = a + 2 * n;  /* A row i+1 */
            double *o = b + n;            /* B row i   */

            for (long i = 1; i < iend; ++i) {
                for (long j = 1; j < jend; ++j) {
                    o[j] = 0.2 * (c[j] + c[j - 1] + c[j + 1] + d[j] + u[j]);
                }
                u += n;
                c += n;
                d += n;
                o += n;
            }
        }

        /* Phase 2: A <- stencil(B). */
        {
            const double *u = b;          /* B row i-1 */
            const double *c = b + n;      /* B row i   */
            const double *d = b + 2 * n;  /* B row i+1 */
            double *o = a + n;            /* A row i   */

            for (long i = 1; i < iend; ++i) {
                for (long j = 1; j < jend; ++j) {
                    o[j] = 0.2 * (c[j] + c[j - 1] + c[j + 1] + d[j] + u[j]);
                }
                u += n;
                c += n;
                d += n;
                o += n;
            }
        }
    }
}
