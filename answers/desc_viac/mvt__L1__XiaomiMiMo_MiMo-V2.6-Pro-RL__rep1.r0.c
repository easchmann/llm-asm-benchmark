/* mvt.c
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * A is an n x n matrix stored row-major: A[i][j] == A[i*n + j].
 * x1, x2, y_1, y_2 hold n elements each; none of the arrays overlap.
 *
 *   x1[i] += sum_j A[i][j] * y_1[j]     (x1 += A   * y_1)
 *   x2[i] += sum_j A[j][i] * y_2[j]     (x2 += A^T * y_2)
 *
 * Loop order notes:
 *   - The first kernel walks A row-wise, so every access stream is sequential.
 *   - The second kernel is written with the row index j of A as the outer
 *     loop and the output index i as the inner loop.  That reads A strictly
 *     as one sequential stream (row j is contiguous in memory) while x2 is
 *     one short contiguous block that stays resident in cache, instead of
 *     striding through A column-wise.
 *   - For every output element the summands are added in increasing j, so
 *     the arithmetic (and the rounding) is exactly the same as in the
 *     textbook formulation.
 */

void mvt(long n, double *x1, double *x2,
         const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* ---- x1 += A * y_1 --------------------------------------------- */
    for (i = 0; i < n; ++i) {
        const double *row = A + i * n;
        double sum = x1[i];

        for (j = 0; j < n; ++j) {
            sum += row[j] * y_1[j];
        }

        x1[i] = sum;
    }

    /* ---- x2 += A^T * y_2 ------------------------------------------- */
    for (j = 0; j < n; ++j) {
        const double *row = A + j * n;   /* row j of A                */
        const double  c   = y_2[j];      /* hoisted out of the loop   */

        for (i = 0; i < n; ++i) {
            x2[i] += row[i] * c;
        }
    }
}
