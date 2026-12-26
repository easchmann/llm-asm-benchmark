void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    for (long i = 0; i < n; i++) {
        double s1 = x1[i];
        double s2 = x2[i];
        const double *row = A + i * n;
        for (long j = 0; j < n; j++) {
            s1 += y_1[j] * row[j];
            s2 += y_2[j] * A[j * n + i];
        }
        x1[i] = s1;
        x2[i] = s2;
    }
}
