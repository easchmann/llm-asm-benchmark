/* biG kernel: q = A * p,  s = r^T * A   (A is n x m, row-major) */

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    /* s <- 0 */
    for (j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    for (i = 0; i < n; i++) {
        const double *Ai = A + i * m;   /* row i of A */
        const double ri = r[i];
        double t = 0.0;

        /* q[i] <- sum_j A[i][j] * p[j] */
        for (j = 0; j < m; j++) {
            t += Ai[j] * p[j];
        }
        q[i] = t;

        /* s[j] <- s[j] + r[i] * A[i][j] */
        for (j = 0; j < m; j++) {
            s[j] += ri * Ai[j];
        }
    }
}
