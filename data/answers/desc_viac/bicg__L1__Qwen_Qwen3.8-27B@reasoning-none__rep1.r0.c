void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* Set every element of s to 0 */
    for (long j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    /* For each row i of A:
       q[i] <- sum over j of A[i][j] * p[j]
       for each column j of A:
           s[j] <- s[j] + r[i] * A[i][j] */
    for (long i = 0; i < n; i++) {
        double q_i = 0.0;
        double r_i = r[i];
        for (long j = 0; j < m; j++) {
            double a_ij = A[i * m + j];
            q_i += a_ij * p[j];
            s[j] += r_i * a_ij;
        }
        q[i] = q_i;
    }
}
