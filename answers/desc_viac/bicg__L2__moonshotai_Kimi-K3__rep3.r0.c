void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    const double *restrict A_r = A;
    double *restrict s_r = s;
    double *restrict q_r = q;
    const double *restrict p_r = p;
    const double *restrict r_r = r;

    for (long j = 0; j < m; ++j) {
        s_r[j] = 0.0;
    }

    for (long i = 0; i < n; ++i) {
        const double *restrict row = A_r + i * m;
        const double ri = r_r[i];
        double qi = 0.0;

        for (long j = 0; j < m; ++j) {
            const double aij = row[j];
            qi += aij * p_r[j];
            s_r[j] += aij * ri;
        }

        q_r[i] = qi;
    }
}
