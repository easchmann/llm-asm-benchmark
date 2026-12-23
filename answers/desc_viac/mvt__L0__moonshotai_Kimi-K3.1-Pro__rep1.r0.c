void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    for (long i = 0; i < n; ++i) {
        const double *row = A + i * n;
        double sum = x1[i];

        for (long j = 0; j < n; ++j)
            sum += row[j] * y_1[j];

        x1[i] = sum;
    }

    /* Traverse A by rows while preserving ascending-j accumulation for
       each element of x2. */
    for (long j = 0; j < n; ++j) {
        const double *row = A + j * n;
        const double y = y_2[j];

        for (long i = 0; i < n; ++i)
            x2[i] += row[i] * y;
    }
}
