void mvt(long n, double *x1, double *x2, const double *y_1,
         const double *y_2, const double *A)
{
    /* x1[i] += sum_j A[i][j] * y_1[j]  (row-wise, cache friendly) */
    for (long i = 0; i < n; i++) {
        const double *row = A + i * n;
        double sum = 0.0;
        for (long j = 0; j < n; j++)
            sum += row[j] * y_1[j];
        x1[i] += sum;
    }

    /* x2[c] += sum_r A[r][c] * y_2[r]
       Iterate over rows so that A is read sequentially and each
       x2[c] accumulates its terms in increasing r order. */
    for (long r = 0; r < n; r++) {
        const double *row = A + r * n;
        const double y = y_2[r];
        for (long c = 0; c < n; c++)
            x2[c] += row[c] * y;
    }
}
