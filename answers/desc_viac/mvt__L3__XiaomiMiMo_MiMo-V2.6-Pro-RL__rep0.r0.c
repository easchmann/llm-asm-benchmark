/*
 * mvt — matrix / transposed-matrix vector products with a row-major n x n
 * matrix A (element (i, j) is A[i*n + j]):
 *
 *      x1 += A   * y_1
 *      x2 += A^T * y_2
 *
 * x1 and x2 are updated in place (their incoming values are the starting
 * points of the accumulations).  The two contributions are accumulated in
 * increasing column/row order, so the results are the same as the naive
 * reference loops; only the loop nesting is chosen for cache locality.
 */

/* Number of entries of x2 that are kept live in cache while the rows of A
   are streamed for the transposed product.                           */
#define MVT_X2_TILE 512

void mvt(long n,
         double *restrict x1,
         double *restrict x2,
         const double *restrict y_1,
         const double *restrict y_2,
         const double *restrict A)
{
    long i, j, i0, i1;

    /* ---------- x1 += A * y_1 ---------- */
    /* One dot product per row of A: the row is read contiguously and the
       accumulation for x1[i] happens in increasing j order.           */
    for (i = 0; i < n; ++i) {
        const double *arow = A + i * n;
        double acc = x1[i];

        for (j = 0; j < n; ++j) {
            acc += arow[j] * y_1[j];
        }

        x1[i] = acc;
    }

    /* ---------- x2 += A^T * y_2 ---------- */
    /* Written as an axpy over the rows of A so that A is streamed
       contiguously.  The output vector is tiled so that the working slice
       of x2 stays in cache across the n passes over the rows.  For every
       fixed i the adds still occur in increasing j order.             */
    for (i0 = 0; i0 < n; i0 += MVT_X2_TILE) {
        i1 = i0 + MVT_X2_TILE;
        if (i1 > n) {
            i1 = n;
        }

        for (j = 0; j < n; ++j) {
            const double *arow = A + j * n + i0;
            const double y2j = y_2[j];

            for (i = i0; i < i1; ++i) {
                x2[i] += arow[i - i0] * y2j;
            }
        }
    }
}
