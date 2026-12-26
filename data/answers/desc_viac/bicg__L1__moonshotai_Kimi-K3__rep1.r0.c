void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    for (j = 0; j < m; j++)
        s[j] = 0.0;

    for (i = 0; i < n; i++) {
        const double *row = A + i * m;
        double sum = 0.0;
        double ri;

        for (j = 0; j < m; j++)
            sum += row[j] * p[j];
        q[i] = sum;

        ri = r[i];
        for (j = 0; j < m; j++)
            s[j] += ri * row[j];
    }
}
