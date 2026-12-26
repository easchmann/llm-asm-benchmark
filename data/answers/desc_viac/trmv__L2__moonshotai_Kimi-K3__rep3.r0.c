/*
 * trmv: y = L x, where L is an n x n lower triangular matrix stored
 * in row-major order (element (i, j) at L[i*n + j]).  Only entries
 * with j <= i are meaningful; entries above the diagonal are ignored.
 */
void trmv(long n, const double *L, const double *x, double *y)
{
    for (long i = 0; i < n; ++i) {
        const double *row = L + i * n;
        const long len = i + 1;          /* number of valid entries in row i */

        /* Four independent accumulators to expose instruction-level
         * parallelism while staying strict-C (no SIMD intrinsics). */
        double s0 = 0.0;
        double s1 = 0.0;
        double s2 = 0.0;
        double s3 = 0.0;

        long j = 0;
        for (; j + 4 <= len; j += 4) {
            s0 += row[j]     * x[j];
            s1 += row[j + 1] * x[j + 1];
            s2 += row[j + 2] * x[j + 2];
            s3 += row[j + 3] * x[j + 3];
        }

        double sum = (s0 + s1) + (s2 + s3);

        for (; j < len; ++j)
            sum += row[j] * x[j];

        y[i] = sum;
    }
}
