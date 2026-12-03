void ref_cross_accumulate(const double *b, double *v, long n, const double *K, double *u, const double *c)
{
    for (long i = 0; i < n; i++)
        for (long j = 0; j < n; j++)
            u[i] = u[i] + K[j * n + i] * b[j];
    for (long j = 0; j < n; j++)
        for (long i = 0; i < n; i++)
            v[j] = v[j] + K[j * n + i] * c[i];
}
