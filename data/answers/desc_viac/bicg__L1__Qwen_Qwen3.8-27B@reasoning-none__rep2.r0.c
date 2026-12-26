#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    /* Initialize s to zero */
    for (j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    /* For each row i */
    for (i = 0; i < n; i++) {
        double qval = 0.0;
        double r_i = r[i];

        /* Compute q[i] = sum_j A[i][j] * p[j] and accumulate s[j] += r[i] * A[i][j] */
        for (j = 0; j < m; j++) {
            double aij = A[i * m + j];
            qval += aij * p[j];
            s[j] += r_i * aij;
        }
        q[i] = qval;
    }
}
