/*
 * trmv: lower-triangular matrix-vector multiply.
 *
 * Computes y = L * x, where L is an n x n row-major matrix whose
 * lower triangle (including the diagonal) is the operative data.
 * Entries above the diagonal are ignored.
 *
 * y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
 */
void trmv(long n, const double *L, const double *x, double *y)
{
    for (long i = 0; i < n; ++i) {
        const double *row = L + i * n;   /* start of row i of L */
        double acc = 0.0;

        for (long j = 0; j <= i; ++j) {
            acc += row[j] * x[j];
        }

        y[i] = acc;
    }
}
