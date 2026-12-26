/*
 * mvt: matrix-vector product and transposed matrix-vector product.
 *
 *   x1[i] += sum_j A[i*n + j] * y_1[j]      (row-wise:    A  * y_1)
 *   x2[i] += sum_j A[j*n + i] * y_2[j]      (column-wise: A^T * y_2)
 *
 * A is n x n, row-major.  No two arrays overlap, so restrict-qualified
 * local aliases are used to let the compiler vectorize the inner loop.
 */
void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    double       *restrict x2r = x2;
    const double *restrict y1r = y_1;
    const double *restrict Ar  = A;

    for (long i = 0; i < n; i++) {
        const double *arow = Ar + i * n;   /* row i of A          */
        const double  y2i  = y_2[i];       /* scale for x2 update */
        double s = 0.0;                    /* accumulator for x1  */

        /* Sequential sweep over the row: one pass streams A, y_1 and
           x2, so both results are produced with unit-stride access. */
        for (long j = 0; j < n; j++) {
            const double aij = arow[j];
            s      += aij * y1r[j];  /* x1[i] += A[i][j] * y_1[j] */
            x2r[j] += aij * y2i;     /* x2[j] += A[i][j] * y_2[i] */
        }

        x1[i] += s;
    }
}
