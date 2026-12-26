void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* The caller guarantees that no two arrays overlap, so restrict is safe. */
    double *restrict px1 = x1;
    double *restrict px2 = x2;
    const double *restrict py1 = y_1;
    const double *restrict py2 = y_2;
    const double *restrict pA = A;

    /* x1 = x1 + A * y_1 */
    for (long i = 0; i < n; ++i) {
        const double *row = pA + i * n;
        double sum = 0.0;
        for (long j = 0; j < n; ++j)
            sum += row[j] * py1[j];
        px1[i] += sum;
    }

    /* x2 = x2 + A^T * y_2 */
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j)
            sum += pA[j * n + i] * py2[j];
        px2[i] += sum;
    }
}
