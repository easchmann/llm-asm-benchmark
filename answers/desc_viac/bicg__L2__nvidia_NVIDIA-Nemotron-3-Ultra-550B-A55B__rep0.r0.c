void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Initialize outputs to zero
    for (long j = 0; j < m; ++j) {
        s[j] = 0.0;
    }
    for (long i = 0; i < n; ++i) {
        q[i] = 0.0;
    }

    // Compute s = A^T r and q = A p
    for (long i = 0; i < n; ++i) {
        const double *row = A + i * m;
        double r_i = r[i];
        for (long j = 0; j < m; ++j) {
            double a = row[j];
            q[i] += a * p[j];
            s[j] += a * r_i;
        }
    }
}
