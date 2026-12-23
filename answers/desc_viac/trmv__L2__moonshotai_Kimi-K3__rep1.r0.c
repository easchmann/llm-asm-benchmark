/* trmv: compute y = L x, where L is an n x n lower triangular matrix
 * stored row-major (only entries with j <= i are read). */
void trmv(long n, const double *L, const double *x, double *y)
{
    const double *restrict Lp = L;
    const double *restrict xp = x;
    double *restrict yp = y;

    for (long i = 0; i < n; i++) {
        const double *row = Lp + i * n;
        const long m = i + 1; /* number of valid entries in row i */
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        long j = 0;

        for (; j + 4 <= m; j += 4) {
            s0 += row[j]     * xp[j];
            s1 += row[j + 1] * xp[j + 1];
            s2 += row[j + 2] * xp[j + 2];
            s3 += row[j + 3] * xp[j + 3];
        }
        for (; j < m; j++) {
            s0 += row[j] * xp[j];
        }

        yp[i] = (s0 + s1) + (s2 + s3);
    }
}
