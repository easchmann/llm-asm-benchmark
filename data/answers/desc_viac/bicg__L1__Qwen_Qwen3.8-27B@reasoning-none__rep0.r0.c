void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* Set every element of s to 0 */
    for (long j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    /* For each row i of A:
       q[i] <- sum over j of A[i][j] * p[j]
       for each column j of A:
           s[j] <- s[j] + r[i] * A[i][j]
    */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        const double ri = r[i];
        for (long j = 0; j < m; j++) {
            double Aij = A[i * m + j];
            sum += Aij * p[j];
            s[j] += ri * Aij;
        }
        q[i] = sum;
    }
}
