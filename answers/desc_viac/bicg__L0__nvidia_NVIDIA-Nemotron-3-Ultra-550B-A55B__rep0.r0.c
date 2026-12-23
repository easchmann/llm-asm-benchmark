void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    for (long i = 0; i < m; i++) {
        s[i] = 0.0;
    }
    for (long i = 0; i < n; i++) {
        q[i] = 0.0;
        for (long j = 0; j < m; j++) {
            double a_ij = A[i * m + j];
            s[j] += r[i] * a_ij;
            q[i] += a_ij * p[j];
        }
    }
}
