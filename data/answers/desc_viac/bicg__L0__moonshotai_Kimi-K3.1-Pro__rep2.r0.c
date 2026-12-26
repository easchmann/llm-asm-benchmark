void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    for (long j = 0; j < m; j++)
        s[j] = 0.0;

    for (long i = 0; i < n; i++) {
        const double *a_row = A + i * m;
        const double r_i = r[i];
        double q_i = 0.0;

        for (long j = 0; j < m; j++) {
            const double a = a_row[j];
            s[j] = s[j] + r_i * a;
            q_i = q_i + a * p[j];
        }

        q[i] = q_i;
    }
}
