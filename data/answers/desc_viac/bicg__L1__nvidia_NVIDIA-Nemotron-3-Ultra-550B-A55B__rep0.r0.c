void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* Initialize output vector s to zero */
    for (long j = 0; j < m; ++j) {
        s[j] = 0.0;
    }

    /* For each row i of A */
    for (long i = 0; i < n; ++i) {
        double q_i = 0.0;
        const double *row = A + i * m;

        /* Compute q[i] = sum_j A[i][j] * p[j]
           and accumulate s[j] += r[i] * A[i][j] */
        for (long j = 0; j < m; ++j) {
            double aij = row[j];
            q_i += aij * p[j];
            s[j] += r[i] * aij;
        }
        q[i] = q_i;
    }
}
