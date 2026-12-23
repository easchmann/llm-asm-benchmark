void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* Local restrict-qualified aliases (the caller guarantees no overlap),
       which helps the compiler generate better code. */
    const double *__restrict a = A;
    const double *__restrict xr = x;
    double *__restrict yr = y;
    double *__restrict tr = tmp;

    for (long j = 0; j < n; j++)
        yr[j] = 0.0;

    for (long i = 0; i < m; i++) {
        const double *__restrict Ai = a + i * n;
        double s = 0.0;

        for (long j = 0; j < n; j++)
            s += Ai[j] * xr[j];

        tr[i] = s;

        for (long j = 0; j < n; j++)
            yr[j] += Ai[j] * s;
    }
}
