void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    long i, j;

    for (j = 0; j < m; ++j) {
        s[j] = 0.0;
    }

    for (i = 0; i < n; ++i) {
        const double *row = A + i * m;
        const double ri = r[i];
        double q_sum = 0.0;

        for (j = 0; j < m; ++j) {
            const double a = row[j];
            q_sum += a * p[j];
            s[j] += a * ri;
        }

        q[i] = q_sum;
    }
}
