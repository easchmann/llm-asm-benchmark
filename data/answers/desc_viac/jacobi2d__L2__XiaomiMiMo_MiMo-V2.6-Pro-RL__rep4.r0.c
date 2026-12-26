/*
 * jacobi2d — two half-steps per timestep of a 5-point Jacobi stencil.
 *
 * Stepping from the initial state, every timestep does
 *
 *     B[i][j] = 0.2 * ( A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j] )
 *     A[i][j] = 0.2 * ( B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j] )
 *
 * for 1 <= i, j <= n-2 only; the border rows and columns of A and B keep the
 * boundary values they had on entry and are never written.
 *
 * A and B are n x n row-major arrays and are guaranteed not to overlap.
 *
 * Implementation notes
 * --------------------
 * The two half-steps of a timestep are fused on a row-by-row basis:
 *
 *      row 1 of B is built first,
 *      then repeatedly:  build row i of B, then build row i-1 of A,
 *      finally build row n-2 of A.
 *
 * When row i-1 of A is produced, rows i-2, i-1 and i of B are already the
 * values of the "half step 1" of the current timestep (B is never written by
 * half step 2), and no A element is written before its last read within the
 * timestep.  This ordering only improves cache behaviour; the computed values
 * are identical to the simple two-pass formulation.  Rows of B are therefore
 * normally still in cache when they are consumed, so each array is streamed
 * roughly once per timestep.
 *
 * The inner loop is contiguous in memory and vectorises automatically; no
 * intrinsics or inline assembly is used.  Plain C11, no library calls.
 */

static inline void jacobi_row(double * restrict dst,
                              const double * restrict north,   /* row i-1     */
                              const double * restrict center,  /* row i       */
                              const double * restrict south,   /* row i+1     */
                              long jfirst, long jlast)
{
    long j;

    for (j = jfirst; j <= jlast; ++j) {
        /* operand order matches the definition exactly */
        dst[j] = 0.2 * (center[j] + center[j - 1] + center[j + 1]
                        + south[j] + north[j]);
    }
}

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* The caller guarantees that A and B do not overlap. */
    double * restrict a = A;
    double * restrict b = B;

    const long jfirst = 1;
    const long jlast  = n - 2;   /* last interior column           */
    const long last   = n - 2;   /* last interior row              */

    long t;

    if (n < 3 || tsteps < 1) return;

    for (t = 0; t < tsteps; ++t) {
        long i;
        long o;

        /* Interior row 1 of B from A rows 0, 1, 2 (row 0 is the boundary). */
        jacobi_row(b + n, a, a + n, a + 2 * n, jfirst, jlast);

        for (i = 2; i <= last; ++i) {
            /* --- half step 1: B row i from A rows i-1, i, i+1 --- */
            o = i * n;
            jacobi_row(b + o, a + o - n, a + o, a + o + n, jfirst, jlast);

            /* --- half step 2: A row i-1 from B rows i-2, i-1, i,
               all of them already the current-timestep values --- */
            o -= n;
            jacobi_row(a + o, b + o - n, b + o, b + o + n, jfirst, jlast);
        }

        /* Last interior row of A from B rows n-3, n-2, n-1 (row n-1 is
           the boundary and keeps its input value). */
        o = last * n;
        jacobi_row(a + o, b + o - n, b + o, b + o + n, jfirst, jlast);
    }
}
