/* mvt:  x1 = x1 + A * y_1 ,  x2 = x2 + A^T * y_2
 *
 * A is n x n, row-major (element (i,j) is A[i*n + j]).  All arrays are
 * disjoint; the dot/cross products are accumulated in the same index order
 * as a naive loop nest would, so the arithmetic is as well defined as
 * possible.
 */

void mvt(long n, double *x1, double *x2,
         const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        const double *Ai = A + i * n;   /* row i of A, unit stride        */
        const double y2i = y_2[i];      /* broadcast for the A^T update   */
        double s = x1[i];               /* seed with the incoming value   */

        /* x1[i] += sum_j A[i][j] * y_1[j]  (running sum, j = 0 .. n-1) */
        for (j = 0; j < n; ++j) {
            s += Ai[j] * y_1[j];
        }
        x1[i] = s;

        /* x2[j] += A[i][j] * y_2[i]  (unit-stride saxpy on row i of A) */
        for (j = 0; j < n; ++j) {
            x2[j] += Ai[j] * y2i;
        }
    }
}
