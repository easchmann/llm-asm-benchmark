void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    for (i = 0; i < n; i++) {
        double sum = x1[i];
        const double *row = A + i * n;
        for (j = 0; j < n; j++)
            sum = sum + row[j] * y_1[j];
        x1[i] = sum;
    }

    for (i = 0; i < n; i++) {
        double sum = x2[i];
        for (j = 0; j < n; j++)
            sum = sum + A[j * n + i] * y_2[j];
        x2[i] = sum;
    }
}
