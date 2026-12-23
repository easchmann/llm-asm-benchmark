void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    for (long i = 0; i < n; ++i) {
        const double *row = A + i * n;
        const double y2_i = y_2[i];
        double sum1 = x1[i];

        for (long j = 0; j < n; ++j) {
            const double aij = row[j];
            sum1 += aij * y_1[j];
            x2[j] += aij * y2_i;
        }

        x1[i] = sum1;
    }
}
