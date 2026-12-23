/* gesummv: combined matrix-vector products
 *
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
 *
 * Matrices are n x n, row-major. No arrays overlap.
 */
void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    /* Local restrict-qualified copies let the compiler optimize freely;
       the function signature itself is unchanged. */
    const double *restrict Ar = A;
    const double *restrict Br = B;
    const double *restrict xr = x;
    double *restrict tmpr = tmp;
    double *restrict yr = y;

    for (long i = 0; i < n; ++i) {
        const double *restrict arow = Ar + i * n;
        const double *restrict brow = Br + i * n;
        double sum_a = 0.0;
        double sum_b = 0.0;

        for (long j = 0; j < n; ++j) {
            double xj = xr[j];
            sum_a += arow[j] * xj;
            sum_b += brow[j] * xj;
        }

        tmpr[i] = sum_a;
        yr[i] = alpha * sum_a + beta * sum_b;
    }
}
