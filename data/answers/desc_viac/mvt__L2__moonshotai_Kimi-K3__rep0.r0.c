void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    for (long i = 0; i < n; i++) {
        const double *row = A + i * n;
        const double y2i = y_2[i];
        double s = 0.0;
        for (long j = 0; j < n; j++) {
            const double a = row[j];
            s     += a * y_1[j];   /* x1 = x1 + A   * y_1 */
            x2[j] += a * y2i;      /* x2 = x2 + A^T * y_2 */
        }
        x1[i] += s;
    }
}
