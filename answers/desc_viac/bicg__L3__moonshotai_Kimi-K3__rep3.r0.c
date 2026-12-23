void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* s = A^T * r  (s has m elements, r has n elements) */
    for (long j = 0; j < m; j++) {
        double sum = 0.0;
        for (long i = 0; i < n; i++) {
            sum += A[i * m + j] * r[i];
        }
        s[j] = sum;
    }

    /* q = A * p  (q has n elements, p has m elements) */
    for (long i = 0; i < n; i++) {
        const double *row = A + i * m;
        double sum = 0.0;
        for (long j = 0; j < m; j++) {
            sum += row[j] * p[j];
        }
        q[i] = sum;
    }
}
