/*
 * trmv: y = L * x, where L is an n x n lower-triangular matrix
 * (entries with j <= i) stored row-major in a full n x n buffer.
 *
 * Elements above the diagonal (j > i) are ignored.
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        const double *row = L + i * n;
        double sum = 0.0;

        for (j = 0; j <= i; ++j) {
            sum += row[j] * x[j];
        }

        y[i] = sum;
    }
}
