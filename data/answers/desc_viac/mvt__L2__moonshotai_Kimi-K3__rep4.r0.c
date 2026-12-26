void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    for (long i = 0; i < n; i++) {
        const double *row = A + i * n;

        /* contribution to x1: x1[i] += sum_j A[i][j] * y_1[j] */
        double s = 0.0;
        for (long j = 0; j < n; j++)
            s += row[j] * y_1[j];
        x1[i] += s;

        /* contribution to x2: x2[j] += A[i][j] * y_2[i] for all j
           (this realizes x2 += A^T y_2) */
        const double yi = y_2[i];
        for (long j = 0; j < n; j++)
            x2[j] += row[j] * yi;
    }
}
