void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    for (long j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < m; j++) {
            sum += A[i * m + j] * p[j];
        }
        q[i] = sum;

        double ri = r[i];
        for (long j = 0; j < m; j++) {
            s[j] += ri * A[i * m + j];
        }
    }
}
