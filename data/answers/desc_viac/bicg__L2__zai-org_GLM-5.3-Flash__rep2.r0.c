#include <stddef.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    /* Initialize s to zero (output only). */
    for (j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    for (i = 0; i < n; i++) {
        const double *row = A + (size_t)i * (size_t)m;
        double ri = r[i];

        /* q[i] = row i of A dotted with p */
        double qsum = 0.0;
        for (j = 0; j < m; j++) {
            double aij = row[j];
            qsum += aij * p[j];
            s[j] += aij * ri;   /* s = A^T r accumulated here */
        }
        q[i] = qsum;
    }
}
