/*
 * mvt - two matrix-vector products with the same row-major matrix A:
 *
 *     x1 <- x1 + A   * y_1
 *     x2 <- x2 + A^T * y_2
 *
 * A is stored row-major: element (i, j) lives at A[i*n + j], so
 *
 *     (A   * y_1)[i] = sum_j A[i*n + j] * y_1[j]
 *     (A^T * y_2)[i] = sum_j A[j*n + i] * y_2[j]
 *
 * x1 and x2 keep their incoming values and simply accumulate.
 *
 * Implementation notes:
 *  - The matrix is scanned row-wise (contiguous in memory) exactly once;
 *    both products are formed in that same pass over A.
 *  -  x1[i] is a dot product with row i, accumulated in ascending j and
 *     written back afterwards.
 *  -  x2 is updated column-wise with the row that is currently being
 *     scanned:  x2[j] += A[i*n + j] * y_2[i].  Written this way the updates
 *     for x2 accumulate in ascending row index i, exactly like the direct
 *     definition sum_i A[i*n + j] * y_2[i].
 *  - Columns are processed in chunks of MVT_BLOCK elements; this keeps the
 *    block of x2 currently being updated in L1 while giving good spatial
 *    locality for A, and does not change the order in which the floating
 *    point additions are performed.
 */

#define MVT_BLOCK 256

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* The documentation guarantees that none of the arrays overlap; the
       restrict pointers let gcc treat them as independent. */
    double * restrict x1r = x1;
    double * restrict x2r = x2;
    const double * restrict y1r = y_1;
    const double * restrict y2r = y_2;
    const double * restrict Ar  = A;

    long i, j, c, cend;

    for (c = 0; c < n; c += (long)MVT_BLOCK) {
        cend = c + (long)MVT_BLOCK;
        if (cend > n) cend = n;

        for (i = 0; i < n; ++i) {
            const double *Ai = Ar + i * n;   /* row i of A          */
            const double y2i = y2r[i];       /* y_2[i], broadcast   */
            double s = x1r[i];               /* running dot product */

            for (j = c; j < cend; ++j) {
                const double a = Ai[j];
                s += a * y1r[j];             /* x1[i] += A(i,j)*y_1[j] */
                x2r[j] += a * y2i;           /* x2[j] += A(i,j)*y_2[i] */
            }

            x1r[i] = s;
        }
    }
}
