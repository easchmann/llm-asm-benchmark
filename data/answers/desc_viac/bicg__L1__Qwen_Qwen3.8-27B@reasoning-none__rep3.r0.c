#include <stdlib.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* Set every element of s to 0 */
    for (long j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    /* For each row i of A */
    for (long i = 0; i < n; i++) {
        /* q[i] <- sum over j of A[i][j] * p[j] */
        double sum = 0.0;
        for (long j = 0; j < m; j++) {
            sum += A[i * m + j] * p[j];
        }
        q[i] = sum;

        /* for each column j of A: s[j] <- s[j] + r[i] * A[i][j] */
        for (long j = 0; j < m; j++) {
            s[j] += r[i] * A[i * m + j];
        }
    }
}
