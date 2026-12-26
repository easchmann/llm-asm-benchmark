/*
 * jacobi2d.c
 *
 * Two half-steps of a 5-point Jacobi stencil applied to the interior of the
 * n x n matrices A and B (row-major, element (i,j) at index i*n+j):
 *
 *     B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *     A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 *
 * repeated tsteps times.  Only the interior 1 <= i,j <= n-2 is written; the
 * border rows and columns of both arrays are fixed boundary values and are
 * never touched.  A and B are disjoint, and n >= 3, tsteps >= 1.
 *
 * The whole interior of B is computed from the current A before any element
 * of A is overwritten, and vice versa, so the two half-steps can safely be
 * carried out as two full sweeps in natural order.  Each sweep is a pure
 * streaming loop nest over contiguous rows, which the compiler can
 * auto-vectorise.
 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* A and B are guaranteed not to overlap: let the compiler know so that
       the two memory streams can be treated as independent. */
    double * restrict a = A;
    double * restrict b = B;

    const long last = n - 2;   /* last interior row/column index */
    long t;

    for (t = 0; t < tsteps; ++t) {
        long i;

        /* ---- half step 1: B[.,.] = 0.2 * stencil5(A) ---- */
        {
            double *bo = b + n;             /* B row 1                       */
            const double *am = a;           /* A row i-1                     */
            const double *ac = a + n;       /* A row i                       */
            const double *ap = a + 2 * n;   /* A row i+1                     */

            for (i = 1; i <= last; ++i) {
                long j;
                for (j = 1; j <= last; ++j) {
                    bo[j] = 0.2 * (ac[j] + ac[j-1] + ac[j+1] + ap[j] + am[j]);
                }
                bo += n;
                am = ac;
                ac = ap;
                ap += n;
            }
        }

        /* ---- half step 2: A[.,.] = 0.2 * stencil5(B) ---- */
        {
            double *ao = a + n;             /* A row 1                       */
            const double *bm = b;           /* B row i-1                     */
            const double *bc = b + n;       /* B row i                       */
            const double *bp = b + 2 * n;   /* B row i+1                     */

            for (i = 1; i <= last; ++i) {
                long j;
                for (j = 1; j <= last; ++j) {
                    ao[j] = 0.2 * (bc[j] + bc[j-1] + bc[j+1] + bp[j] + bm[j]);
                }
                ao += n;
                bm = bc;
                bc = bp;
                bp += n;
            }
        }
    }
}
