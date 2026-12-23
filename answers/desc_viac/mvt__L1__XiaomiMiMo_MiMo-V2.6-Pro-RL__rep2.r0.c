/*
 * mvt.c
 *
 * Matrix-vector products with a row-major n x n matrix A
 * (element (i,j) is A[i*n + j]):
 *
 *     x1[i] += sum_j A[i][j] * y_1[j]      (row-wise  product)
 *     x2[i] += sum_j A[j][i] * y_2[j]      (column-wise product)
 *
 * x1 and x2 are read and updated in place.  No two arrays overlap, n >= 1.
 */

/* Width of the contiguous block of x2 handled at a time in the second loop. */
enum { MVT_BLOCK = 64 };

void mvt(long n, double *x1, double *x2,
         const double *y_1, const double *y_2, const double *A)
{
    /* The arrays do not overlap, so restrict lets the compiler keep the
       accumulator of the column-wise loop in a register. */
    double * restrict X1 = x1;
    double * restrict X2 = x2;
    const double * restrict Y1 = y_1;
    const double * restrict Y2 = y_2;
    const double * restrict M  = A;

    long i, j, k;

    if (n <= 0)
        return;

    /* x1 = x1 + A * y_1
       One dot product per row: A and y_1 are both read with unit stride. */
    for (i = 0; i < n; ++i) {
        const double * row = M + i * n;
        double s = X1[i];
        for (j = 0; j < n; ++j) {
            s += row[j] * Y1[j];
        }
        X1[i] = s;
    }

    /* x2 = x2 + A^T * y_2
       Walk the rows of A and add each row of A, scaled by y_2[j], to a
       contiguous block of x2.  A row and the x2 block are both touched with
       unit stride, and the x2 block stays in cache across the j loop.  For a
       fixed i the contributions are still added in the order j = 0 .. n-1,
       exactly as in the straight definition. */
    for (k = 0; k < n; k += MVT_BLOCK) {
        long kmax = k + MVT_BLOCK;
        if (kmax > n)
            kmax = n;

        for (j = 0; j < n; ++j) {
            const double * row = M + j * n;
            double s = Y2[j];
            long p;
            for (p = k; p < kmax; ++p) {
                X2[p] += row[p] * s;
            }
        }
    }
}
