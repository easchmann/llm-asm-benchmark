/* trmv: lower-triangular matrix-vector multiply.
 *
 * For each row i:
 *     y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
 *
 * Only the lower triangle of L (j <= i) is read; the upper
 * triangle is ignored.
 */
void trmv(long n, const double *L, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *row = L + i * n;
        double sum = 0.0;
        for (long j = 0; j <= i; j++) {
            sum += row[j] * x[j];
        }
        y[i] = sum;
    }
}
