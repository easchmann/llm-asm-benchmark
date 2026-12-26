void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* The caller guarantees none of the arrays overlap, so restrict is safe
       and lets the compiler keep values in registers / vectorize. */
    double *restrict x1r = x1;
    double *restrict x2r = x2;
    const double *restrict y1r = y_1;
    const double *restrict y2r = y_2;
    const double *restrict Ar  = A;

    /* Single cache-friendly pass over A, row by row (row-major layout):
       - row dot product with y_1 accumulates into x1[i]:
             x1[i] += sum_j A[i][j] * y_1[j]
       - row i scattered into x2 accumulates the column (A^T) product.
         The whole row is scaled by y_2[i], because the summation index
         of the column product is the row index of A:
             x2[j] += sum_i A[i][j] * y_2[i]
                     = x2[i'] += sum_j A[j][i'] * y_2[j]   (renamed indices) */
    for (long i = 0; i < n; ++i) {
        const double *row = Ar + i * n;
        const double y2i = y2r[i];
        double s = 0.0;

        for (long j = 0; j < n; ++j) {
            const double a = row[j];
            s      += a * y1r[j];
            x2r[j] += a * y2i;
        }

        x1r[i] += s;
    }
}
