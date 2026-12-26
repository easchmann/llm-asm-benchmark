/*
 * atax: computes y = A^T * (A * x)
 *
 *   A: m x n matrix in row-major order, A[i*n + j] is element (i, j)
 *   x: n-element input vector
 *   y: n-element output vector (initial contents undefined)
 *   tmp: m-element scratch array
 *
 * Plain C11; relies only on the guaranteed non-overlap of the arrays
 * (expressed via restrict-qualified local pointers so the compiler can
 * schedule/vectorize the loops without aliasing concerns).
 */
void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    const double *restrict Av = A;
    const double *restrict xv = x;
    double *restrict yv = y;
    double *restrict tv = tmp;

    /* set every element of y to 0 */
    for (long j = 0; j < n; ++j)
        yv[j] = 0.0;

    for (long i = 0; i < m; ++i) {
        const double *restrict row = Av + i * n;

        /* tmp[i] = sum over j of A[i][j] * x[j] */
        double s = 0.0;
        for (long j = 0; j < n; ++j)
            s += row[j] * xv[j];
        tv[i] = s;

        /* y[j] += A[i][j] * tmp[i] for all j */
        for (long j = 0; j < n; ++j)
            yv[j] += row[j] * s;
    }
}
