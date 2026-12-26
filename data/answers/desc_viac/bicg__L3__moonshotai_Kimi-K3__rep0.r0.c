void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    const double *restrict a_mat = A;
    const double *restrict pp = p;
    const double *restrict rr = r;
    double *restrict ss = s;
    double *restrict qq = q;

    for (long j = 0; j < m; ++j) {
        ss[j] = 0.0;
    }

    const long n_block = n - (n % 4);
    const double *row0 = a_mat;
    long i = 0;

    for (; i < n_block; i += 4) {
        const double *row1 = row0 + m;
        const double *row2 = row1 + m;
        const double *row3 = row2 + m;

        const double r0 = rr[i];
        const double r1 = rr[i + 1];
        const double r2 = rr[i + 2];
        const double r3 = rr[i + 3];

        double q0 = 0.0;
        double q1 = 0.0;
        double q2 = 0.0;
        double q3 = 0.0;

        for (long j = 0; j < m; ++j) {
            const double a0 = row0[j];
            const double a1 = row1[j];
            const double a2 = row2[j];
            const double a3 = row3[j];
            const double pv = pp[j];

            q0 += a0 * pv;
            q1 += a1 * pv;
            q2 += a2 * pv;
            q3 += a3 * pv;

            ss[j] += (a0 * r0 + a1 * r1) + (a2 * r2 + a3 * r3);
        }

        qq[i] = q0;
        qq[i + 1] = q1;
        qq[i + 2] = q2;
        qq[i + 3] = q3;

        row0 = row3 + m;
    }

    for (; i < n; ++i) {
        const double ri = rr[i];
        double qi = 0.0;

        for (long j = 0; j < m; ++j) {
            const double av = row0[j];
            qi += av * pp[j];
            ss[j] += av * ri;
        }

        qq[i] = qi;
        row0 += m;
    }
}
