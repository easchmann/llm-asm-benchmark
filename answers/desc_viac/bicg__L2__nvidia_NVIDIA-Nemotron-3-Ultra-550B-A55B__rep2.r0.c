void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Initialize output vectors to zero
    for (long j = 0; j < m; ++j) {
        s[j] = 0.0;
    }
    for (long i = 0; i < n; ++i) {
        q[i] = 0.0;
    }

    // Compute s = A^T * r and q = A * p in a single pass over A
    for (long i = 0; i < n; ++i) {
        double ri = r[i];
        for (long j = 0; j < m; ++j) {
            double a = A[i * m + j];
            q[i] += a * p[j];
            s[j] += a * ri;
        }
    }
}
