/* trmv: y = L x, where L is an n x n lower triangular matrix stored
   row-major.  Only entries with j <= i are read; the strictly upper
   triangle is ignored. */

void trmv(long n, const double *L, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *row = L + i * n;   /* row i of L */
        double sum = 0.0;
        for (long j = 0; j <= i; j++) {
            sum += row[j] * x[j];
        }
        y[i] = sum;
    }
}
