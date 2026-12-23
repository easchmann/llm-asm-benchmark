void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    for (long i = 0; i < n; i++) {
        const double *row = A + i * n;
        const double y2i = y_2[i];
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += row[j] * y_1[j];
            x2[j] += row[j] * y2i;
        }
        x1[i] += sum;
    }
}
