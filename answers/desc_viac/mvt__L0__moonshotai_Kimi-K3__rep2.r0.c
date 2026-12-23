void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* x1[i] += sum_j A[i][j] * y_1[j] */
    for (long i = 0; i < n; i++) {
        double s = x1[i];
        const double *row = A + i * n;
        for (long j = 0; j < n; j++)
            s += row[j] * y_1[j];
        x1[i] = s;
    }

    /* x2[i] += sum_j A[j][i] * y_2[j] */
    for (long i = 0; i < n; i++) {
        double s = x2[i];
        for (long j = 0; j < n; j++)
            s += A[j * n + i] * y_2[j];
        x2[i] = s;
    }
}
