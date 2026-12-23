void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;
    
    /* Compute s = A^T r: s[j] = sum over i of A[i*m + j] * r[i] */
    for (j = 0; j < m; j++) {
        double sum = 0.0;
        for (i = 0; i < n; i++) {
            sum += A[i * m + j] * r[i];
        }
        s[j] = sum;
    }
    
    /* Compute q = A p: q[i] = sum over j of A[i*m + j] * p[j] */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < m; j++) {
            sum += A[i * m + j] * p[j];
        }
        q[i] = sum;
    }
}
