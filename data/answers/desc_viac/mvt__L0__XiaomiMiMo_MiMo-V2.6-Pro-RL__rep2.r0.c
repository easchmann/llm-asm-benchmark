/*
 * mvt:  x1 := x1 + A * y_1   and   x2 := x2 + A^T * y_2
 *
 * A is an n x n matrix stored row-major, i.e. element (i, j) is A[i*n + j].
 * x1, x2, y_1, y_2 have n elements; x1 and x2 are read-modify-write (their
 * entry values are kept and only the products are added on top).
 */

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* The arrays are known not to overlap, so restrict-qualified aliases may
     * be used here to let the compiler emit simple vectorizable loops. */
    double * restrict p_x1 = x1;
    double * restrict p_x2 = x2;
    const double * restrict p_y1 = y_1;
    const double * restrict p_y2 = y_2;
    const double * restrict p_A  = A;

    /* x1 += A * y_1 : rows of A are traversed sequentially, and for each row
     * the products are accumulated in the very same order as the reference
     * loop (j = 0, 1, ..., n-1), so the rounding of every addition is
     * reproduced exactly. */
    for (long i = 0; i < n; ++i) {
        const double * restrict row = p_A + i * n;
        double acc = p_x1[i];

        for (long j = 0; j < n; ++j) {
            acc += row[j] * p_y1[j];
        }
        p_x1[i] = acc;
    }

    /* x2 += A^T * y_2 : the loops are exchanged with respect to the reference
     * code.  The inner loop over i is therefore a contiguous AXPY on a row of
     * A and on x2, while the accumulation order for every single x2[i] is
     * still j = 0, 1, ..., n-1, i.e. bit-for-bit identical to the reference. */
    for (long j = 0; j < n; ++j) {
        const double * restrict row = p_A + j * n;
        const double y = p_y2[j];

        for (long i = 0; i < n; ++i) {
            p_x2[i] += row[i] * y;
        }
    }
}
