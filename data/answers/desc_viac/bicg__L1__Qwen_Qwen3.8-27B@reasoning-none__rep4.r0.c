#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* Initialize s to zero */
    for (long j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    /* For each row i of A */
    for (long i = 0; i < n; i++) {
        /* Compute q[i] = sum over j of A[i][j] * p[j] */
        double q_val = 0.0;
        for (long j = 0; j < m; j++) {
            q_val += A[i * m + j] * p[j];
        }
        q[i] = q_val;

        /* For each column j of A: s[j] += r[i] * A[i][j] */
        for (long j = 0; j < m; j++) {
            s[j] += r[i] * A[i * m + j];
        }
    }
}
