void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    for (long i = 0; i < m; ++i) {
        s[i] = 0.0;
    }

    for (long i = 0; i < n; ++i) {
        const double *Ai = A + i * m;
        const double ri = r[i];
        double qi = 0.0;

        for (long j = 0; j < m; ++j) {
            const double aij = Ai[j];
            s[j] = s[j] + ri * aij;
            qi = qi + aij * p[j];
        }

        q[i] = qi;
    }
}
