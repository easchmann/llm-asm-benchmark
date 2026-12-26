void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;
    
    for (i = 0; i < m; i++)
        s[i] = 0.0;
    
    for (i = 0; i < n; i++) {
        q[i] = 0.0;
        double ri = r[i];
        for (j = 0; j < m; j++) {
            double aij = A[i * m + j];
            s[j] = s[j] + ri * aij;
            q[i] = q[i] + aij * p[j];
        }
    }
}
