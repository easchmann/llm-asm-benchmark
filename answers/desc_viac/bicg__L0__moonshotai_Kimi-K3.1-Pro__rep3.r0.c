void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    for (long j = 0; j < m; ++j) {
        s[j] = 0.0;
    }

    for (long i = 0; i < n; ++i) {
        const double *row = A + i * m;
        const double ri = r[i];
        double qi = 0.0;

        for (long j = 0; j < m; ++j) {
            const double aij = row[j];
            s[j] = s[j] + ri * aij;
            qi = qi + aij * p[j];
        }

        q[i] = qi;
    }
}
