void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    double *restrict x1r = x1;
    double *restrict x2r = x2;
    const double *restrict y1r = y_1;
    const double *restrict y2r = y_2;
    const double *restrict Ar = A;

    for (long i = 0; i < n; ++i) {
        const double *row = Ar + i * n;
        double sum = x1r[i];

        for (long j = 0; j < n; ++j)
            sum += row[j] * y1r[j];

        x1r[i] = sum;
    }

    /* Traverse A by rows while preserving the addition order for each x2[i]. */
    for (long j = 0; j < n; ++j) {
        const double *row = Ar + j * n;
        const double y2j = y2r[j];

        for (long i = 0; i < n; ++i)
            x2r[i] += row[i] * y2j;
    }
}
