/* trmv.c -- lower-triangular matrix-vector multiply.
 *
 * Computes y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 * L is row-major n x n; only the lower triangle (j <= i) is read.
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
