void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    for (j = 0; j < m; j++)
        s[j] = 0.0;

    for (i = 0; i < n; i++) {
        const double *Ai = A + i * m;
        double ri = r[i];
        double qi = 0.0;
        for (j = 0; j < m; j++) {
            double a = Ai[j];
            qi  += a * p[j];
            s[j] += a * ri;
        }
        q[i] = qi;
    }
}
