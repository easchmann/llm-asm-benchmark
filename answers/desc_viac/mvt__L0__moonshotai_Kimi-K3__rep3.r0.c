void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    for (long i = 0; i < n; i++) {
        const double *row = A + i * n;
        double s = x1[i];
        for (long j = 0; j < n; j++)
            s += row[j] * y_1[j];
        x1[i] = s;
    }

    for (long i = 0; i < n; i++) {
        double s = x2[i];
        for (long j = 0; j < n; j++)
            s += A[j * n + i] * y_2[j];
        x2[i] = s;
    }
}
