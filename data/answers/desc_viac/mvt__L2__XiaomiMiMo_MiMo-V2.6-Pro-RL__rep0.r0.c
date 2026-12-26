/*  mvt - two matrix-vector products
 *
 *      x1 <- x1 + A   * y_1
 *      x2 <- x2 + A^T * y_2
 *
 *  A is an n x n matrix in row-major order: A[i*n + j] is element (i, j).
 *  All five arrays have n valid elements and are disjoint; x1 and x2 are
 *  updated in place, i.e. their incoming values are the start values of the
 *  accumulation.
 *
 *  Implementation notes
 *  --------------------
 *  A is walked one row at a time (always with unit stride), and each row is
 *  used for both products before it is dropped, so every element of A is
 *  brought in from memory only once and then hits in the caches.
 *
 *  * x1[i] is accumulated in increasing column order starting from its
 *    incoming value, exactly as  x1[i] += A[i][j] * y_1[j]  would.
 *  * the row i of A contributes  A[i][j] * y_2[i]  to x2[j]; because the rows
 *    are visited with increasing i, every x2[j] receives its contributions in
 *    exactly the same order (and with the same products) as the loop
 *    x2[j] += A[i][j] * y_2[i] with i increasing.  Hence the results are
 *    bit-for-bit those of the straightforward two-loop formulation, while the
 *    matrix is streamed with unit stride (which lets the compiler
 *    auto-vectorise the x2 loop).
 */

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* The arrays are guaranteed not to overlap; the local aliases tell the
     * compiler exactly that. */
    double *restrict X1       = x1;
    double *restrict X2       = x2;
    const double *restrict Y1 = y_1;
    const double *restrict Y2 = y_2;
    const double *restrict M  = A;

    for (long i = 0; i < n; ++i) {
        const double *const Mi = M + i * n;

        /* X1[i] += sum_j Mi[j] * Y1[j], summed with increasing j */
        {
            double s = X1[i];
            for (long j = 0; j < n; ++j) {
                s += Mi[j] * Y1[j];
            }
            X1[i] = s;
        }

        /* X2 += Mi * Y2[i]: the i-th row's contribution to A^T * y_2 */
        {
            const double y2i = Y2[i];
            for (long j = 0; j < n; ++j) {
                X2[j] += Mi[j] * y2i;
            }
        }
    }
}
