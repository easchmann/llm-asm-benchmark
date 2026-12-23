/* mvt: matrix-vector products with matrix-vector additions.
 *
 *   x1 += A   * y_1      (A applied as-is)
 *   x2 += A^T * y_2      (A applied transposed)
 *
 * Memory layout: A is stored row-major as an n x n matrix, i.e. the
 * element (i, j) lives at A[i*n + j].  x1, x2, y_1 and y_2 each hold n
 * elements.  x1 and x2 are input/output: their initial contents are
 * preserved and the products are accumulated into them.  The caller
 * guarantees that no two of the six arrays overlap; n >= 1.
 *
 * Strategy (single row-major traversal of A per product):
 *   - x1[i] gets one row-wise dot product, accumulated in a local
 *     variable so that x1 is stored once per row instead of once per
 *     element.
 *   - x2 gets one row-wise AXPY per row: since A is row-major, the
 *     contribution of row i to x2 is  y_2[i] * A(i, :),  which is a
 *     unit-stride update of x2.  Accumulation over i happens in
 *     increasing row order, matching the natural summation order of
 *     x2[j] += sum_i A[i,j] * y_2[i].
 */

void mvt(long n,
         double *x1,
         double *x2,
         const double *y_1,
         const double *y_2,
         const double *A)
{
    /* The arrays provably do not overlap, so local restrict-qualified
     * aliases let the compiler drop all aliasing guards in the inner
     * loops and vectorise the AXPY part. */
    double * restrict p_x1 = x1;
    double * restrict p_x2 = x2;
    const double * restrict p_y1 = y_1;
    const double * restrict p_y2 = y_2;
    const double * restrict p_A  = A;

    if (n <= 0) {
        return;
    }

    /* ---- x1 += A * y_1 ------------------------------------------------ */
    {
        double *       out = p_x1;
        const double * row = p_A;

        for (long i = 0; i < n; ++i) {
            const double * a = row;
            double sum = 0.0;

            for (long j = 0; j < n; ++j) {
                sum += a[j] * p_y1[j];
            }

            out[i] += sum;
            row += n;
        }
    }

    /* ---- x2 += A^T * y_2 ---------------------------------------------- */
    {
        double *       out = p_x2;
        const double * row = p_A;

        for (long i = 0; i < n; ++i) {
            const double * a = row;
            const double   t = p_y2[i];
            double *       o = out;

            for (long j = 0; j < n; ++j) {
                o[j] += a[j] * t;
            }

            row += n;
        }
    }
}
