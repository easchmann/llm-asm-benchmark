void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    for (long j = 0; j < m; ++j) {
        s[j] = 0.0;
    }

    for (long i = 0; i < n; ++i) {
        const double *row = A + i * m;
        const double ri = r[i];
        double sum = 0.0;

        for (long j = 0; j < m; ++j) {
            const double aij = row[j];
            sum += aij * p[j];
            s[j] += ri * aij;
        }

        q[i] = sum;
    }
}
