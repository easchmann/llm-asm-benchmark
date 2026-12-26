void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    for (long j = 0; j < m; j++)
        s[j] = 0.0;

    for (long i = 0; i < n; i++) {
        const double *Ai = A + i * m;
        double qi = 0.0;
        const double ri = r[i];
        for (long j = 0; j < m; j++) {
            qi += Ai[j] * p[j];
            s[j] += ri * Ai[j];
        }
        q[i] = qi;
    }
}
