void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    for (long i = 0; i < m; i++) {
        s[i] = 0.0;
    }

    for (long i = 0; i < n; i++) {
        const double ri = r[i];
        const double *row = A + i * m;
        double qi = 0.0;

        for (long j = 0; j < m; j++) {
            const double a = row[j];
            s[j] = s[j] + ri * a;
            qi = qi + a * p[j];
        }

        q[i] = qi;
    }
}
