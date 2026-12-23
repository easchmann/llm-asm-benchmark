void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    for (long i = 0; i < n; ++i) {
        double acc = x1[i];
        const double *row = A + i * n;

        for (long j = 0; j < n; ++j) {
            acc = acc + row[j] * y_1[j];
        }

        x1[i] = acc;
    }

    for (long i = 0; i < n; ++i) {
        double acc = x2[i];

        for (long j = 0; j < n; ++j) {
            acc = acc + A[j * n + i] * y_2[j];
        }

        x2[i] = acc;
    }
}
