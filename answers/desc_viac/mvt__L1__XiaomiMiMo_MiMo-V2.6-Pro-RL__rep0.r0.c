/* mvt.c
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * A is an n x n matrix in row-major order: A[i][j] == A[i * n + j].
 * x1, x2, y_1, y_2 hold n elements each, and no two arrays overlap.
 *
 *   x1[i] += sum_j A[i][j] * y_1[j]      (rows of A)
 *   x2[i] += sum_j A[j][i] * y_2[j]      (columns of A)
 *
 * Loop order:
 *   The first pass walks down the rows of A, so both the reads of A and of
 *   y_1 are unit-stride.
 *   The second pass walks over the rows of A and accumulates into x2.  A
 *   direct column-wise loop would stride by n through A; here A and x2 are
 *   both touched with unit stride instead.  For every x2[i] the products are
 *   added in the order j = 0 .. n-1, exactly as in the direct column loop,
 *   so the rounding behaviour is unchanged.
 *
 * Plain C11, no headers required.
 */

void mvt(long n, double *x1, double *x2,
         const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* x1[i] += sum_j A[i][j] * y_1[j] */
    for (i = 0; i < n; ++i) {
        const double *row = A + i * n;
        double s = x1[i];

        for (j = 0; j < n; ++j) {
            s += row[j] * y_1[j];
        }
        x1[i] = s;
    }

    /* x2[i] += sum_j A[j][i] * y_2[j] */
    for (j = 0; j < n; ++j) {
        const double *row = A + j * n;
        const double y = y_2[j];

        for (i = 0; i < n; ++i) {
            x2[i] += row[i] * y;
        }
    }
}
