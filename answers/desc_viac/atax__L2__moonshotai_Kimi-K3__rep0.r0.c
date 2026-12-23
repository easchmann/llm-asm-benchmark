void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* The problem statement guarantees the arrays do not overlap. */
    const double *restrict Ar = A;
    const double *restrict xr = x;
    double *restrict yr = y;
    double *restrict tr = tmp;

    /* tmp = A * x  (one dot product per row of A) */
    for (long i = 0; i < m; ++i) {
        const double *row = Ar + i * n;
        double s = 0.0;
        for (long j = 0; j < n; ++j)
            s += row[j] * xr[j];
        tr[i] = s;
    }

    /* y = A^T * tmp, computed row-wise for cache-friendly access to A:
       y = 0; then for each row i: y += A[i][:] * tmp[i].            */
    for (long j = 0; j < n; ++j)
        yr[j] = 0.0;

    for (long i = 0; i < m; ++i) {
        const double *row = Ar + i * n;
        double t = tr[i];
        for (long j = 0; j < n; ++j)
            yr[j] += row[j] * t;
    }
}
